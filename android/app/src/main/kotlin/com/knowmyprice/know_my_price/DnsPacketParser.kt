package com.knowmyprice.know_my_price

import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger

/**
 * Pure Kotlin RFC 1035 DNS packet parser and IPv4/UDP packet builder
 * for the local DNS-only VpnService monitor.
 */
object DnsPacketParser {
    private const val IP_PROTOCOL_UDP = 17
    private const val DNS_PORT = 53
    private const val MIN_IPV4_HEADER_LEN = 20
    private const val UDP_HEADER_LEN = 8
    private const val DNS_HEADER_LEN = 12
    private const val MAX_COMPRESSION_JUMPS = 10
    private const val MAX_LABELS = 128

    private val ipIdentificationCounter = AtomicInteger(1)

    data class ParsedDnsPacket(
        val ipHeaderLength: Int,
        val srcIp: ByteArray,
        val dstIp: ByteArray,
        val srcPort: Int,
        val dstPort: Int,
        val dnsPayload: ByteArray,
        val domain: String,
        val queryType: String,
    )

    /**
     * Parses a raw IPv4 UDP packet destined for port 53 containing a DNS query.
     * Returns null for non-IPv4, non-UDP, non-port-53, malformed, or non-query packets.
     */
    fun parseIpv4UdpDnsQuery(packet: ByteArray, length: Int): ParsedDnsPacket? {
        if (length < MIN_IPV4_HEADER_LEN + UDP_HEADER_LEN + DNS_HEADER_LEN || length > packet.size) {
            return null
        }

        val version = (packet[0].toInt() ushr 4) and 0x0F
        if (version != 4) {
            return null
        }

        val ihl = (packet[0].toInt() and 0x0F) * 4
        if (ihl < MIN_IPV4_HEADER_LEN || ihl + UDP_HEADER_LEN + DNS_HEADER_LEN > length) {
            return null
        }

        val ipTotalLength = readUInt16(packet, 2)
        if (ipTotalLength < ihl + UDP_HEADER_LEN + DNS_HEADER_LEN) {
            return null
        }
        val effectiveLength = minOf(length, ipTotalLength)

        val protocol = packet[9].toInt() and 0xFF
        if (protocol != IP_PROTOCOL_UDP) {
            return null
        }

        val srcPort = readUInt16(packet, ihl)
        val dstPort = readUInt16(packet, ihl + 2)
        if (dstPort != DNS_PORT) {
            return null
        }

        val udpLength = readUInt16(packet, ihl + 4)
        if (udpLength < UDP_HEADER_LEN + DNS_HEADER_LEN || ihl + udpLength > effectiveLength) {
            return null
        }

        val dnsStart = ihl + UDP_HEADER_LEN
        val dnsLength = udpLength - UDP_HEADER_LEN
        val dnsPayload = packet.copyOfRange(dnsStart, dnsStart + dnsLength)

        // DNS Header: flags at bytes 2..3; QR bit (0x8000) must be 0 for queries
        val flags = readUInt16(dnsPayload, 2)
        if ((flags and 0x8000) != 0) {
            return null
        }

        val qdCount = readUInt16(dnsPayload, 4)
        if (qdCount < 1) {
            return null
        }

        val parsedName = parseDomainName(dnsPayload, DNS_HEADER_LEN) ?: return null
        val (domain, nextOffset) = parsedName
        if (domain.isEmpty() || nextOffset + 4 > dnsPayload.size) {
            return null
        }

        val qTypeCode = readUInt16(dnsPayload, nextOffset)
        val queryType = when (qTypeCode) {
            1 -> "A"
            28 -> "AAAA"
            65 -> "HTTPS"
            else -> "OTHER"
        }

        val srcIp = packet.copyOfRange(12, 16)
        val dstIp = packet.copyOfRange(16, 20)

        return ParsedDnsPacket(
            ipHeaderLength = ihl,
            srcIp = srcIp,
            dstIp = dstIp,
            srcPort = srcPort,
            dstPort = dstPort,
            dnsPayload = dnsPayload,
            domain = domain,
            queryType = queryType,
        )
    }

    /**
     * Builds a valid IPv4 + UDP response packet wrapping [dnsResponse] with swapped
     * source/destination IP addresses and UDP ports, including valid IPv4 & UDP checksums.
     */
    fun buildIpv4UdpResponse(query: ParsedDnsPacket, dnsResponse: ByteArray): ByteArray? {
        val udpLength = UDP_HEADER_LEN + dnsResponse.size
        val totalLength = MIN_IPV4_HEADER_LEN + udpLength
        if (totalLength > 65535) {
            return null
        }

        val out = ByteArray(totalLength)

        // --- IPv4 Header (20 bytes) ---
        out[0] = 0x45.toByte() // Version 4, IHL 5 (20 bytes)
        out[1] = 0x00.toByte() // DSCP / ECN
        writeUInt16(out, 2, totalLength)
        writeUInt16(out, 4, ipIdentificationCounter.getAndIncrement() and 0xFFFF)
        writeUInt16(out, 6, 0x4000) // Don't Fragment
        out[8] = 64.toByte() // TTL
        out[9] = IP_PROTOCOL_UDP.toByte()
        // Header checksum bytes 10..11 left 0 before computing
        // Swap src and dst IP
        System.arraycopy(query.dstIp, 0, out, 12, 4)
        System.arraycopy(query.srcIp, 0, out, 16, 4)

        val ipChecksum = computeIpv4HeaderChecksum(out, 0, MIN_IPV4_HEADER_LEN)
        writeUInt16(out, 10, ipChecksum)

        // --- UDP Header (8 bytes) ---
        val udpOffset = MIN_IPV4_HEADER_LEN
        // Swap src and dst ports
        writeUInt16(out, udpOffset, query.dstPort)
        writeUInt16(out, udpOffset + 2, query.srcPort)
        writeUInt16(out, udpOffset + 4, udpLength)
        // UDP checksum bytes udpOffset+6..udpOffset+7 left 0 before computing

        // --- DNS Payload ---
        System.arraycopy(dnsResponse, 0, out, udpOffset + UDP_HEADER_LEN, dnsResponse.size)

        val udpChecksum = computeUdpChecksum(
            srcIp = query.dstIp,
            dstIp = query.srcIp,
            udpPacket = out,
            udpOffset = udpOffset,
            udpLength = udpLength,
        )
        writeUInt16(out, udpOffset + 6, udpChecksum)

        return out
    }

    /**
     * Parses an RFC 1035 domain name safely (handles compression pointers and prevents loops).
     * Returns Pair(lowercaseDomain, offsetAfterNameInOriginalPosition) or null if invalid.
     */
    private fun parseDomainName(dns: ByteArray, startOffset: Int): Pair<String, Int>? {
        val labels = ArrayList<String>(6)
        var offset = startOffset
        var endOffset = -1
        var jumps = 0
        var labelCount = 0
        var totalChars = 0
        val visitedPointers = HashSet<Int>()

        while (offset < dns.size) {
            val lenByte = dns[offset].toInt() and 0xFF

            if (lenByte == 0) {
                if (endOffset == -1) {
                    endOffset = offset + 1
                }
                break
            }

            val topTwoBits = lenByte and 0xC0
            if (topTwoBits == 0xC0) {
                // Compression pointer (2 bytes)
                if (offset + 1 >= dns.size) {
                    return null
                }
                if (endOffset == -1) {
                    endOffset = offset + 2
                }
                val pointer = ((lenByte and 0x3F) shl 8) or (dns[offset + 1].toInt() and 0xFF)
                if (pointer >= dns.size || !visitedPointers.add(pointer) || ++jumps > MAX_COMPRESSION_JUMPS) {
                    return null
                }
                offset = pointer
                continue
            } else if (topTwoBits != 0) {
                // Reserved / invalid label type
                return null
            }

            // Standard label of length 1..63
            val labelStart = offset + 1
            val labelEnd = labelStart + lenByte
            if (labelEnd > dns.size || ++labelCount > MAX_LABELS) {
                return null
            }
            totalChars += lenByte + 1
            if (totalChars > 255) {
                return null
            }

            val label = String(dns, labelStart, lenByte, Charsets.US_ASCII)
            labels.add(label)
            offset = labelEnd
        }

        if (endOffset == -1 || labels.isEmpty()) {
            return null
        }

        val domain = labels.joinToString(".").lowercase(Locale.US)
        return Pair(domain, endOffset)
    }

    private fun computeIpv4HeaderChecksum(data: ByteArray, offset: Int, length: Int): Int {
        var sum = 0
        var i = offset
        val end = offset + length
        while (i < end) {
            val word = ((data[i].toInt() and 0xFF) shl 8) or (data[i + 1].toInt() and 0xFF)
            sum += word
            i += 2
        }
        while ((sum ushr 16) != 0) {
            sum = (sum and 0xFFFF) + (sum ushr 16)
        }
        return sum.inv() and 0xFFFF
    }

    private fun computeUdpChecksum(
        srcIp: ByteArray,
        dstIp: ByteArray,
        udpPacket: ByteArray,
        udpOffset: Int,
        udpLength: Int,
    ): Int {
        var sum = 0

        // IPv4 pseudo-header
        sum += ((srcIp[0].toInt() and 0xFF) shl 8) or (srcIp[1].toInt() and 0xFF)
        sum += ((srcIp[2].toInt() and 0xFF) shl 8) or (srcIp[3].toInt() and 0xFF)
        sum += ((dstIp[0].toInt() and 0xFF) shl 8) or (dstIp[1].toInt() and 0xFF)
        sum += ((dstIp[2].toInt() and 0xFF) shl 8) or (dstIp[3].toInt() and 0xFF)
        sum += IP_PROTOCOL_UDP
        sum += udpLength

        // UDP header + payload
        var i = udpOffset
        val end = udpOffset + udpLength
        while (i + 1 < end) {
            val word = ((udpPacket[i].toInt() and 0xFF) shl 8) or (udpPacket[i + 1].toInt() and 0xFF)
            sum += word
            i += 2
        }
        if (i < end) {
            // Odd byte padded with 0 on the right
            sum += (udpPacket[i].toInt() and 0xFF) shl 8
        }

        while ((sum ushr 16) != 0) {
            sum = (sum and 0xFFFF) + (sum ushr 16)
        }

        val result = sum.inv() and 0xFFFF
        // Per RFC 768, a computed checksum of 0 is transmitted as 0xFFFF
        return if (result == 0) 0xFFFF else result
    }

    private fun readUInt16(data: ByteArray, offset: Int): Int {
        return ((data[offset].toInt() and 0xFF) shl 8) or (data[offset + 1].toInt() and 0xFF)
    }

    private fun writeUInt16(data: ByteArray, offset: Int, value: Int) {
        data[offset] = ((value ushr 8) and 0xFF).toByte()
        data[offset + 1] = (value and 0xFF).toByte()
    }
}
