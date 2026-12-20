package com.knowmyprice.know_my_price

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.util.Log
import io.flutter.plugin.common.EventChannel
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ThreadFactory
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

/**
 * Local DNS-only VpnService that routes only a virtual DNS IP (10.0.0.2/32)
 * through the TUN interface so regular app traffic never enters the VPN tunnel.
 */
class DnsMonitorVpnService : VpnService() {

    private val serviceLock = Any()
    private val tunWriteLock = Any()

    private var vpnInterface: ParcelFileDescriptor? = null
    private var readerThread: Thread? = null
    private var forwardExecutor: ExecutorService? = null
    private var currentUpstreamDns: String = DEFAULT_UPSTREAM_DNS

    private lateinit var signalCollector: DeviceSignalCollector

    @Volatile
    private var cachedForegroundApp: String? = null

    @Volatile
    private var cachedForegroundAppTs: Long = 0L

    override fun onCreate() {
        super.onCreate()
        signalCollector = DeviceSignalCollector(applicationContext)
        ensureNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        if (action == ACTION_STOP) {
            stopVpn()
            return START_NOT_STICKY
        }

        val requestedUpstream = intent?.getStringExtra(EXTRA_UPSTREAM_DNS)
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: DEFAULT_UPSTREAM_DNS

        if (!startForegroundCompat()) {
            Log.e(TAG, "Unable to enter foreground for DnsMonitorVpnService")
            stopVpn()
            return START_NOT_STICKY
        }

        synchronized(serviceLock) {
            if (isRunning && vpnInterface != null && currentUpstreamDns == requestedUpstream) {
                return START_NOT_STICKY
            }
            teardownTunnelLocked()
            currentUpstreamDns = requestedUpstream
            startTunnelLocked(requestedUpstream)
        }

        return START_NOT_STICKY
    }

    override fun onRevoke() {
        Log.i(TAG, "VPN permission revoked by system")
        stopVpn()
        super.onRevoke()
    }

    override fun onDestroy() {
        synchronized(serviceLock) {
            teardownTunnelLocked()
        }
        super.onDestroy()
    }

    private fun stopVpn() {
        synchronized(serviceLock) {
            teardownTunnelLocked()
        }
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Throwable) {
            // Ignore if not currently foreground
        }
        stopSelf()
    }

    private fun startTunnelLocked(upstreamDns: String) {
        val builder = Builder()
            .setSession("Know My Price DNS Monitor")
            .setMtu(1500)
            .addAddress(VPN_ADDRESS, 32)
            .addDnsServer(VIRTUAL_DNS_ADDRESS)
            .addRoute(VIRTUAL_DNS_ADDRESS, 32)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            builder.setMetered(false)
        }

        // Prevent our own app's traffic from looping back through the TUN
        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Throwable) {
            // Safe to ignore
        }

        val pfd = try {
            builder.establish()
        } catch (e: Throwable) {
            Log.e(TAG, "Failed to establish VPN interface", e)
            null
        }

        if (pfd == null) {
            Log.e(TAG, "VpnService.Builder.establish() returned null")
            isRunning = false
            stopSelf()
            return
        }

        vpnInterface = pfd
        isRunning = true

        val poolCounter = AtomicInteger(1)
        val executor = Executors.newFixedThreadPool(
            FORWARD_THREAD_POOL_SIZE,
            ThreadFactory { r ->
                Thread(r, "kmp-dns-fwd-${poolCounter.getAndIncrement()}").apply {
                    isDaemon = true
                }
            },
        )
        forwardExecutor = executor

        val reader = Thread(
            { runTunReadLoop(pfd, upstreamDns, executor) },
            "kmp-dns-tun-reader",
        ).apply {
            isDaemon = true
        }
        readerThread = reader
        reader.start()
        Log.i(TAG, "DNS-only VPN started (upstream=$upstreamDns)")
    }

    private fun teardownTunnelLocked() {
        isRunning = false

        val pfd = vpnInterface
        vpnInterface = null
        if (pfd != null) {
            try {
                pfd.close()
            } catch (_: Throwable) {
                // Ignore
            }
        }

        val reader = readerThread
        readerThread = null
        reader?.interrupt()

        val executor = forwardExecutor
        forwardExecutor = null
        executor?.shutdownNow()
    }

    private fun runTunReadLoop(
        pfd: ParcelFileDescriptor,
        upstreamDns: String,
        executor: ExecutorService,
    ) {
        val tunInput = FileInputStream(pfd.fileDescriptor)
        val tunOutput = FileOutputStream(pfd.fileDescriptor)
        val readBuffer = ByteArray(32767)

        try {
            while (isRunning && !Thread.currentThread().isInterrupted) {
                val length = try {
                    tunInput.read(readBuffer)
                } catch (_: IOException) {
                    if (!isRunning) break
                    continue
                }

                if (length < 0) {
                    break
                }
                if (length == 0) {
                    continue
                }

                val parsed = DnsPacketParser.parseIpv4UdpDnsQuery(readBuffer, length) ?: continue
                val timestampMs = System.currentTimeMillis()

                try {
                    executor.execute {
                        handleDnsQuery(parsed, timestampMs, upstreamDns, tunOutput)
                    }
                } catch (_: Throwable) {
                    // Executor shutting down
                }
            }
        } catch (e: Throwable) {
            if (isRunning) {
                Log.w(TAG, "TUN read loop terminated unexpectedly", e)
            }
        } finally {
            try {
                tunInput.close()
            } catch (_: Throwable) {
            }
            try {
                tunOutput.close()
            } catch (_: Throwable) {
            }
        }
    }

    private fun handleDnsQuery(
        query: DnsPacketParser.ParsedDnsPacket,
        timestampMs: Long,
        upstreamDns: String,
        tunOutput: FileOutputStream,
    ) {
        val fgHint = getCachedForegroundAppHint(timestampMs)
        recordDnsEvent(
            domain = query.domain,
            queryType = query.queryType,
            timestampMs = timestampMs,
            foregroundAppHint = fgHint,
        )

        var dnsResponse = forwardToUpstream(query.dnsPayload, upstreamDns, UPSTREAM_TIMEOUT_MS)
        if (dnsResponse == null && upstreamDns != FALLBACK_UPSTREAM_DNS && isRunning) {
            dnsResponse = forwardToUpstream(query.dnsPayload, FALLBACK_UPSTREAM_DNS, FALLBACK_TIMEOUT_MS)
        }
        if (dnsResponse == null || !isRunning) {
            return
        }

        val responsePacket = DnsPacketParser.buildIpv4UdpResponse(query, dnsResponse) ?: return
        synchronized(tunWriteLock) {
            if (!isRunning) return
            try {
                tunOutput.write(responsePacket)
                tunOutput.flush()
            } catch (_: IOException) {
                // TUN closed during shutdown
            }
        }
    }

    private fun forwardToUpstream(
        dnsPayload: ByteArray,
        upstreamIp: String,
        timeoutMs: Int,
    ): ByteArray? {
        var socket: DatagramSocket? = null
        return try {
            socket = DatagramSocket()
            if (!protect(socket)) {
                Log.w(TAG, "VpnService.protect(socket) returned false")
                return null
            }
            socket.soTimeout = timeoutMs

            val upstreamAddr = InetAddress.getByName(upstreamIp)
            val sendPacket = DatagramPacket(dnsPayload, dnsPayload.size, upstreamAddr, DNS_PORT)
            socket.send(sendPacket)

            val responseBuf = ByteArray(MAX_DNS_UDP_RESPONSE_BYTES)
            val receivePacket = DatagramPacket(responseBuf, responseBuf.size)
            socket.receive(receivePacket)

            if (receivePacket.length > 0) {
                responseBuf.copyOf(receivePacket.length)
            } else {
                null
            }
        } catch (_: Throwable) {
            null
        } finally {
            try {
                socket?.close()
            } catch (_: Throwable) {
            }
        }
    }

    private fun getCachedForegroundAppHint(nowMs: Long): String? {
        val age = nowMs - cachedForegroundAppTs
        if (age in 0 until FOREGROUND_HINT_CACHE_MS) {
            return cachedForegroundApp
        }
        val hint = try {
            signalCollector.getRecentForegroundAppHint()
        } catch (_: Throwable) {
            null
        }
        cachedForegroundApp = hint
        cachedForegroundAppTs = nowMs
        return hint
    }

    private fun ensureNotificationChannel() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            "Know My Price DNS Monitor",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Shows when local DNS-only privacy monitoring is active."
            setShowBadge(false)
        }
        nm.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPendingIntent = PendingIntent.getActivity(
            this,
            0,
            openAppIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val stopIntent = Intent(this, DnsMonitorVpnService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val smallIcon = applicationInfo.icon.takeIf { it != 0 } ?: android.R.drawable.ic_dialog_info

        val stopAction = Notification.Action.Builder(
            null as Icon?,
            "Stop",
            stopPendingIntent,
        ).build()

        return Notification.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setContentTitle("Know My Price DNS Monitor")
            .setContentText("Monitoring local DNS queries only (traffic bypasses VPN)")
            .setSmallIcon(smallIcon)
            .setOngoing(true)
            .setContentIntent(openPendingIntent)
            .addAction(stopAction)
            .build()
    }

    private fun startForegroundCompat(): Boolean {
        return try {
            val notification = buildNotification()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Throwable) {
            Log.e(TAG, "startForeground failed", e)
            false
        }
    }

    companion object {
        private const val TAG = "DnsMonitorVpnService"
        private const val NOTIFICATION_CHANNEL_ID = "kmp_dns_monitor_channel"
        private const val NOTIFICATION_ID = 10042

        private const val VPN_ADDRESS = "10.0.0.1"
        private const val VIRTUAL_DNS_ADDRESS = "10.0.0.2"
        private const val DEFAULT_UPSTREAM_DNS = "1.1.1.1"
        private const val FALLBACK_UPSTREAM_DNS = "8.8.8.8"
        private const val DNS_PORT = 53
        private const val UPSTREAM_TIMEOUT_MS = 2500
        private const val FALLBACK_TIMEOUT_MS = 1500
        private const val MAX_DNS_UDP_RESPONSE_BYTES = 4096
        private const val FORWARD_THREAD_POOL_SIZE = 8
        private const val FOREGROUND_HINT_CACHE_MS = 1500L
        private const val MAX_PENDING_EVENTS = 1000

        const val ACTION_START = "com.knowmyprice.know_my_price.action.START_DNS_VPN"
        const val ACTION_STOP = "com.knowmyprice.know_my_price.action.STOP_DNS_VPN"
        const val EXTRA_UPSTREAM_DNS = "upstream_dns"

        @Volatile
        var isRunning: Boolean = false
            private set

        private val totalQueriesCounter = AtomicLong(0L)
        val totalQueriesCaptured: Long
            get() = totalQueriesCounter.get()

        private val pendingEvents = ConcurrentLinkedQueue<Map<String, Any?>>()
        private val pendingCount = AtomicInteger(0)

        @Volatile
        private var eventSink: EventChannel.EventSink? = null

        private val mainHandler = Handler(Looper.getMainLooper())

        fun setEventSink(sink: EventChannel.EventSink?) {
            eventSink = sink
        }

        fun drainPendingEvents(): List<Map<String, Any?>> {
            val drained = ArrayList<Map<String, Any?>>()
            while (true) {
                val item = pendingEvents.poll() ?: break
                pendingCount.decrementAndGet()
                drained.add(item)
            }
            if (pendingCount.get() < 0) {
                pendingCount.set(0)
            }
            return drained
        }

        private fun recordDnsEvent(
            domain: String,
            queryType: String,
            timestampMs: Long,
            foregroundAppHint: String?,
        ) {
            totalQueriesCounter.incrementAndGet()

            val event = mapOf<String, Any?>(
                "domain" to domain,
                "queryType" to queryType,
                "timestampMs" to timestampMs,
                "foregroundAppHint" to foregroundAppHint,
            )

            if (eventSink == null) {
                enqueuePendingEvent(event)
                return
            }

            mainHandler.post {
                val sink = eventSink
                if (sink != null) {
                    try {
                        sink.success(event)
                    } catch (_: Throwable) {
                        enqueuePendingEvent(event)
                    }
                } else {
                    enqueuePendingEvent(event)
                }
            }
        }

        private fun enqueuePendingEvent(event: Map<String, Any?>) {
            while (pendingCount.get() >= MAX_PENDING_EVENTS) {
                if (pendingEvents.poll() != null) {
                    pendingCount.decrementAndGet()
                } else {
                    break
                }
            }
            pendingEvents.offer(event)
            pendingCount.incrementAndGet()
        }
    }
}
