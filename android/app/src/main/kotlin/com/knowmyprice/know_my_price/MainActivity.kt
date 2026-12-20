package com.knowmyprice.know_my_price

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private lateinit var signalCollector: DeviceSignalCollector

    private val mainHandler = Handler(Looper.getMainLooper())
    private val backgroundExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "kmp-native-worker").apply { isDaemon = true }
    }

    private var pendingVpnResult: MethodChannel.Result? = null
    private var pendingUpstreamDns: String = DEFAULT_UPSTREAM_DNS
    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingSharedFilePath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        signalCollector = DeviceSignalCollector(applicationContext)
        handleIncomingSharedIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingSharedIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!::signalCollector.isInitialized) {
            signalCollector = DeviceSignalCollector(applicationContext)
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, DNS_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    DnsMonitorVpnService.setEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    DnsMonitorVpnService.setEventSink(null)
                }
            })
    }

    override fun onDestroy() {
        DnsMonitorVpnService.setEventSink(null)
        pendingVpnResult = null
        pendingLocationResult = null
        backgroundExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPassiveDeviceSignals" -> {
                backgroundExecutor.execute {
                    try {
                        val signals = signalCollector.getPassiveDeviceSignals()
                        mainHandler.post { result.success(signals) }
                    } catch (e: Throwable) {
                        mainHandler.post {
                            result.error("PASSIVE_SIGNALS_ERROR", e.message, null)
                        }
                    }
                }
            }

            "getActiveDeviceSignals" -> {
                val requestPermissions = call.argument<Boolean>("requestPermissions") ?: false
                if (requestPermissions && !signalCollector.hasLocationPermission()) {
                    // If a previous request is somehow still pending, resolve it before replacing
                    pendingLocationResult?.let { previous ->
                        collectActiveSignalsAsync(previous)
                    }
                    pendingLocationResult = result
                    try {
                        requestPermissions(
                            arrayOf(
                                Manifest.permission.ACCESS_COARSE_LOCATION,
                                Manifest.permission.ACCESS_FINE_LOCATION,
                            ),
                            REQ_CODE_LOCATION,
                        )
                    } catch (_: Throwable) {
                        val pending = pendingLocationResult
                        pendingLocationResult = null
                        if (pending != null) {
                            collectActiveSignalsAsync(pending)
                        }
                    }
                } else {
                    collectActiveSignalsAsync(result)
                }
            }

            "openUsageStatsSettings" -> {
                result.success(signalCollector.openUsageStatsSettings())
            }

            "openPrivateDnsSettings" -> {
                result.success(signalCollector.openPrivateDnsSettings())
            }

            "startDnsVpn" -> {
                val upstreamDns = call.argument<String>("upstreamDns")
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                    ?: DEFAULT_UPSTREAM_DNS
                handleStartDnsVpn(upstreamDns, result)
            }

            "stopDnsVpn" -> {
                handleStopDnsVpn(result)
            }

            "getDnsVpnStatus" -> {
                result.success(
                    mapOf(
                        "supported" to true,
                        "isRunning" to DnsMonitorVpnService.isRunning,
                        "totalQueriesCaptured" to DnsMonitorVpnService.totalQueriesCaptured,
                        "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                    ),
                )
            }

            "drainPendingDnsEvents" -> {
                result.success(DnsMonitorVpnService.drainPendingEvents())
            }

            "getPendingSharedFile" -> {
                val path = pendingSharedFilePath
                pendingSharedFilePath = null
                result.success(path)
            }

            else -> result.notImplemented()
        }
    }

    private fun collectActiveSignalsAsync(result: MethodChannel.Result) {
        backgroundExecutor.execute {
            try {
                val signals = signalCollector.getActiveDeviceSignals()
                mainHandler.post { result.success(signals) }
            } catch (e: Throwable) {
                mainHandler.post {
                    result.error("ACTIVE_SIGNALS_ERROR", e.message, null)
                }
            }
        }
    }

    private fun handleStartDnsVpn(upstreamDns: String, result: MethodChannel.Result) {
        val prepareIntent = try {
            VpnService.prepare(this)
        } catch (_: Throwable) {
            result.success(
                mapOf(
                    "started" to false,
                    "reason" to "error",
                    "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                ),
            )
            return
        }

        if (prepareIntent != null) {
            // Resolve any stale pending result to prevent hanging Futures
            pendingVpnResult?.success(
                mapOf(
                    "started" to false,
                    "reason" to "permission_denied",
                    "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                ),
            )
            pendingVpnResult = result
            pendingUpstreamDns = upstreamDns
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(prepareIntent, REQ_CODE_VPN)
            } catch (_: Throwable) {
                pendingVpnResult = null
                result.success(
                    mapOf(
                        "started" to false,
                        "reason" to "error",
                        "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                    ),
                )
            }
        } else {
            val started = launchDnsVpnService(upstreamDns)
            result.success(
                mapOf(
                    "started" to started,
                    "reason" to if (started) "ok" else "error",
                    "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                ),
            )
        }
    }

    private fun launchDnsVpnService(upstreamDns: String): Boolean {
        return try {
            val serviceIntent = Intent(this, DnsMonitorVpnService::class.java).apply {
                action = DnsMonitorVpnService.ACTION_START
                putExtra(DnsMonitorVpnService.EXTRA_UPSTREAM_DNS, upstreamDns)
            }
            startForegroundService(serviceIntent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun handleStopDnsVpn(result: MethodChannel.Result) {
        try {
            if (DnsMonitorVpnService.isRunning) {
                val stopIntent = Intent(this, DnsMonitorVpnService::class.java).apply {
                    action = DnsMonitorVpnService.ACTION_STOP
                }
                startService(stopIntent)
            } else {
                stopService(Intent(this, DnsMonitorVpnService::class.java))
            }
            result.success(true)
        } catch (_: Throwable) {
            try {
                stopService(Intent(this, DnsMonitorVpnService::class.java))
            } catch (_: Throwable) {
            }
            result.success(true)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_CODE_VPN) {
            val result = pendingVpnResult
            val upstreamDns = pendingUpstreamDns
            pendingVpnResult = null

            if (result != null) {
                if (resultCode == Activity.RESULT_OK) {
                    val started = launchDnsVpnService(upstreamDns)
                    result.success(
                        mapOf(
                            "started" to started,
                            "reason" to if (started) "ok" else "error",
                            "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                        ),
                    )
                } else {
                    result.success(
                        mapOf(
                            "started" to false,
                            "reason" to "permission_denied",
                            "privateDnsMode" to signalCollector.getPrivateDnsMode(),
                        ),
                    )
                }
            }
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == REQ_CODE_LOCATION) {
            val result = pendingLocationResult
            pendingLocationResult = null
            if (result != null) {
                collectActiveSignalsAsync(result)
            }
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun handleIncomingSharedIntent(intent: Intent?) {
        if (intent == null) return
        val uri: Uri = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }
            else -> null
        } ?: return

        try {
            if (uri.scheme == "file") {
                val path = uri.path
                if (!path.isNullOrBlank() && File(path).exists()) {
                    pendingSharedFilePath = path
                }
                return
            }

            if (uri.scheme == "content") {
                contentResolver.openInputStream(uri)?.use { input ->
                    val cacheFile = File(cacheDir, "shared_import_${System.currentTimeMillis()}.ndjson")
                    FileOutputStream(cacheFile).use { output ->
                        input.copyTo(output)
                    }
                    pendingSharedFilePath = cacheFile.absolutePath
                }
            }
        } catch (_: Throwable) {
            // Safely ignore unreadable shared URIs
        }
    }

    companion object {
        private const val METHOD_CHANNEL = "com.knowmyprice.kmp/native"
        private const val DNS_EVENTS_CHANNEL = "com.knowmyprice.kmp/dns_events"
        private const val DEFAULT_UPSTREAM_DNS = "1.1.1.1"
        private const val REQ_CODE_VPN = 4101
        private const val REQ_CODE_LOCATION = 4102
    }
}
