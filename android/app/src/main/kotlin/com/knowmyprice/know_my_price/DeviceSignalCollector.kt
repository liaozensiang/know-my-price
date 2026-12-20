package com.knowmyprice.know_my_price

import android.Manifest
import android.annotation.SuppressLint
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.os.StatFs
import android.provider.Settings
import android.telephony.TelephonyManager
import android.util.DisplayMetrics
import android.view.WindowManager
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.sqrt

/**
 * Collects Level 0 (zero-permission passive) and Level 1 (permission-gated active)
 * device profiling signals strictly matching docs/platform_channel_spec.md.
 */
class DeviceSignalCollector(private val context: Context) {

    fun getPassiveDeviceSignals(): Map<String, Any?> {
        val batteryInfo = readBatteryInfo()
        val (screenWidthPx, screenHeightPx, density) = readScreenMetrics()
        val (totalStorageGb, freeStorageGb) = readStorageInfoGb()
        val locale = formatLocale(Locale.getDefault())
        val tz = TimeZone.getDefault()
        val nowMs = System.currentTimeMillis()

        val manufacturer = Build.MANUFACTURER?.takeIf { it.isNotBlank() } ?: "Unknown"
        val model = Build.MODEL?.takeIf { it.isNotBlank() } ?: "Unknown"
        val osVersion = "Android ${Build.VERSION.RELEASE ?: "Unknown"} (API ${Build.VERSION.SDK_INT})"

        return mapOf(
            "platform" to "android",
            "manufacturer" to manufacturer,
            "model" to model,
            "modelIdentifier" to model,
            "osVersion" to osVersion,
            "batteryLevel" to batteryInfo.level,
            "isCharging" to batteryInfo.isCharging,
            "isLowPowerMode" to isLowPowerMode(),
            "networkType" to getNetworkType(),
            "carrierName" to getCarrierName(),
            "locale" to locale,
            "timezone" to tz.id,
            "timezoneOffsetMinutes" to (tz.getOffset(nowMs) / 60_000),
            "screenWidthPx" to screenWidthPx,
            "screenHeightPx" to screenHeightPx,
            "devicePixelRatio" to density,
            "fontScale" to context.resources.configuration.fontScale.toDouble(),
            "isDarkMode" to isDarkMode(),
            "totalMemoryMb" to getTotalMemoryMb(),
            "totalStorageGb" to totalStorageGb,
            "freeStorageGb" to freeStorageGb,
            "motionState" to sampleMotionState(),
            "privateDnsMode" to getPrivateDnsMode(),
            "capturedAtMs" to nowMs,
        )
    }

    fun getActiveDeviceSignals(): Map<String, Any?> {
        val locationGranted = hasLocationPermission()
        val location = if (locationGranted) getBestLastKnownLocation() else null
        val usageGranted = hasUsageStatsPermission()
        val installedApps = getInstalledNonSystemApps()
        val recentUsage = if (usageGranted) getRecentUsageTop20() else emptyList()

        return mapOf(
            "locationPermissionGranted" to locationGranted,
            "latitude" to location?.latitude,
            "longitude" to location?.longitude,
            "locationAccuracyMeters" to location?.takeIf { it.hasAccuracy() }?.accuracy?.toDouble(),
            "speedMetersPerSec" to location?.takeIf { it.hasSpeed() }?.speed?.toDouble(),
            "usageStatsGranted" to usageGranted,
            "installedApps" to installedApps,
            "recentUsage" to recentUsage,
            "capturedAtMs" to System.currentTimeMillis(),
        )
    }

    fun hasLocationPermission(): Boolean {
        val fine = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        val coarse = context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    fun hasUsageStatsPermission(): Boolean {
        return try {
            val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
                ?: return false
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    context.packageName,
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    context.packageName,
                )
            }
            if (mode == AppOpsManager.MODE_DEFAULT) {
                context.checkCallingOrSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) ==
                    PackageManager.PERMISSION_GRANTED
            } else {
                mode == AppOpsManager.MODE_ALLOWED
            }
        } catch (_: Throwable) {
            false
        }
    }

    fun getPrivateDnsMode(): String {
        try {
            val setting = Settings.Global.getString(context.contentResolver, "private_dns_mode")
            when (setting?.lowercase(Locale.US)) {
                "off" -> return "off"
                "opportunistic" -> return "opportunistic"
                "hostname" -> return "strict"
            }
        } catch (_: Throwable) {
            // Fall through to LinkProperties check
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                val activeNetwork = cm?.activeNetwork
                val lp = if (activeNetwork != null) cm.getLinkProperties(activeNetwork) else null
                if (lp != null) {
                    return when {
                        !lp.privateDnsServerName.isNullOrBlank() -> "strict"
                        lp.isPrivateDnsActive -> "opportunistic"
                        else -> "off"
                    }
                }
            } catch (_: Throwable) {
                // Ignore
            }
        }

        return "unknown"
    }

    /**
     * Best-effort lookup of the most recently active non-self foreground app
     * for attributing DNS queries when UsageStats permission is granted.
     */
    fun getRecentForegroundAppHint(): String? {
        if (!hasUsageStatsPermission()) return null
        return try {
            val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
                ?: return null
            val now = System.currentTimeMillis()
            val windowStart = now - 5 * 60_000L

            val events = usm.queryEvents(windowStart, now)
            val event = UsageEvents.Event()
            var latestPkg: String? = null
            var latestTs = 0L

            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                val isForegroundEvent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
                } else {
                    @Suppress("DEPRECATION")
                    event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND
                }
                if (isForegroundEvent) {
                    val pkg = event.packageName
                    if (!pkg.isNullOrBlank() &&
                        pkg != context.packageName &&
                        pkg != "com.android.systemui" &&
                        event.timeStamp >= latestTs
                    ) {
                        latestPkg = pkg
                        latestTs = event.timeStamp
                    }
                }
            }

            if (latestPkg != null) {
                return latestPkg
            }

            // Fallback to aggregated usage stats in the last 5 minutes
            val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, windowStart, now)
            stats?.asSequence()
                ?.filter {
                    it.packageName != context.packageName &&
                        it.packageName != "com.android.systemui" &&
                        it.lastTimeUsed >= windowStart
                }
                ?.maxByOrNull { it.lastTimeUsed }
                ?.packageName
        } catch (_: Throwable) {
            null
        }
    }

    fun openUsageStatsSettings(): Boolean {
        val directIntent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
            data = Uri.parse("package:${context.packageName}")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            context.startActivity(directIntent)
            true
        } catch (_: ActivityNotFoundException) {
            try {
                val fallbackIntent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(fallbackIntent)
                true
            } catch (_: Throwable) {
                false
            }
        } catch (_: Throwable) {
            false
        }
    }

    fun openPrivateDnsSettings(): Boolean {
        val candidates = listOf(
            Settings.ACTION_WIRELESS_SETTINGS,
            Settings.ACTION_NETWORK_OPERATOR_SETTINGS,
            Settings.ACTION_SETTINGS,
        )
        for (action in candidates) {
            try {
                val intent = Intent(action).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                return true
            } catch (_: Throwable) {
                // Try next fallback
            }
        }
        return false
    }

    // ---- Internal Helpers ----

    private data class BatteryInfo(val level: Int, val isCharging: Boolean)

    private fun readBatteryInfo(): BatteryInfo {
        var level = -1
        var isCharging = false

        try {
            val bm = context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            if (bm != null) {
                val capacity = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                if (capacity in 0..100) {
                    level = capacity
                }
                isCharging = bm.isCharging
            }
        } catch (_: Throwable) {
            // Fall through to sticky broadcast
        }

        try {
            val intent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            if (intent != null) {
                if (level !in 0..100) {
                    val rawLevel = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                    val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                    if (rawLevel >= 0 && scale > 0) {
                        level = ((rawLevel * 100f) / scale).toInt().coerceIn(0, 100)
                    }
                }
                val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                val plugged = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0)
                isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL ||
                    plugged != 0
            }
        } catch (_: Throwable) {
            // Keep values from BatteryManager
        }

        return BatteryInfo(level = level, isCharging = isCharging)
    }

    private fun isLowPowerMode(): Boolean {
        return try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isPowerSaveMode == true
        } catch (_: Throwable) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun getNetworkType(): String {
        return try {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return "unknown"
            val activeNetwork = cm.activeNetwork ?: return "offline"
            val caps = cm.getNetworkCapabilities(activeNetwork) ?: return "offline"

            if (!caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                return "offline"
            }
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                return "wifi"
            }
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) {
                return resolveCellularGeneration()
            }
            "unknown"
        } catch (_: Throwable) {
            "unknown"
        }
    }

    @SuppressLint("MissingPermission")
    private fun resolveCellularGeneration(): String {
        return try {
            val tm = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
                ?: return "cellular"
            val dataType = tm.dataNetworkType
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                    dataType == TelephonyManager.NETWORK_TYPE_NR -> "cellular_5g"
                dataType == TelephonyManager.NETWORK_TYPE_LTE -> "cellular_4g"
                else -> "cellular"
            }
        } catch (_: SecurityException) {
            // Expected on Android 10+ without READ_PHONE_STATE (Level 0 is zero-permission)
            "cellular"
        } catch (_: Throwable) {
            "cellular"
        }
    }

    private fun getCarrierName(): String? {
        return try {
            val tm = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            tm?.networkOperatorName?.trim()?.takeIf { it.isNotEmpty() }
        } catch (_: Throwable) {
            null
        }
    }

    private fun formatLocale(locale: Locale): String {
        val lang = locale.language.orEmpty()
        val country = locale.country.orEmpty()
        return when {
            lang.isNotEmpty() && country.isNotEmpty() -> "${lang}_${country}"
            lang.isNotEmpty() -> lang
            else -> locale.toString()
        }
    }

    private fun readScreenMetrics(): Triple<Int, Int, Double> {
        val resourcesMetrics = context.resources.displayMetrics
        val density = resourcesMetrics.density.toDouble()
        var widthPx = resourcesMetrics.widthPixels
        var heightPx = resourcesMetrics.heightPixels

        try {
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            if (wm != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val bounds = wm.currentWindowMetrics.bounds
                    if (bounds.width() > 0 && bounds.height() > 0) {
                        widthPx = bounds.width()
                        heightPx = bounds.height()
                    }
                } else {
                    val realMetrics = DisplayMetrics()
                    @Suppress("DEPRECATION")
                    wm.defaultDisplay?.getRealMetrics(realMetrics)
                    if (realMetrics.widthPixels > 0 && realMetrics.heightPixels > 0) {
                        widthPx = realMetrics.widthPixels
                        heightPx = realMetrics.heightPixels
                    }
                }
            }
        } catch (_: Throwable) {
            // Fall back to resources displayMetrics
        }

        return Triple(widthPx, heightPx, density)
    }

    private fun isDarkMode(): Boolean {
        val nightModeFlags = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return nightModeFlags == Configuration.UI_MODE_NIGHT_YES
    }

    private fun getTotalMemoryMb(): Int? {
        return try {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                ?: return null
            val info = ActivityManager.MemoryInfo()
            am.getMemoryInfo(info)
            if (info.totalMem > 0L) (info.totalMem / (1024L * 1024L)).toInt() else null
        } catch (_: Throwable) {
            null
        }
    }

    private fun readStorageInfoGb(): Pair<Int?, Int?> {
        return try {
            val stat = StatFs(Environment.getDataDirectory().path)
            val bytesPerGb = 1024L * 1024L * 1024L
            val totalGb = ((stat.blockCountLong * stat.blockSizeLong) / bytesPerGb).toInt()
            val freeGb = ((stat.availableBlocksLong * stat.blockSizeLong) / bytesPerGb).toInt()
            Pair(totalGb, freeGb)
        } catch (_: Throwable) {
            Pair(null, null)
        }
    }

    /**
     * Briefly samples accelerometer magnitude variance (~220ms) off the main thread
     * to classify stationary vs walking vs in_vehicle.
     */
    private fun sampleMotionState(): String {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            return "stationary"
        }

        val sm = try {
            context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        } catch (_: Throwable) {
            null
        } ?: return "unknown"

        val accelerometer = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return "unknown"

        val samples = ArrayList<Double>(12)
        val latch = CountDownLatch(1)
        val targetSamples = 8

        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent?) {
                val values = event?.values ?: return
                if (values.size < 3) return
                val mag = sqrt(
                    (values[0] * values[0] + values[1] * values[1] + values[2] * values[2]).toDouble(),
                )
                synchronized(samples) {
                    samples.add(mag)
                    if (samples.size >= targetSamples) {
                        latch.countDown()
                    }
                }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }

        return try {
            val registered = sm.registerListener(listener, accelerometer, SensorManager.SENSOR_DELAY_GAME)
            if (!registered) return "stationary"
            latch.await(220, TimeUnit.MILLISECONDS)
            val snapshot = synchronized(samples) { samples.toList() }
            if (snapshot.size < 2) {
                "stationary"
            } else {
                val mean = snapshot.average()
                var varianceSum = 0.0
                for (v in snapshot) {
                    val diff = v - mean
                    varianceSum += diff * diff
                }
                val variance = varianceSum / snapshot.size
                when {
                    variance < 0.35 -> "stationary"
                    variance < 3.5 -> "walking"
                    else -> "in_vehicle"
                }
            }
        } catch (_: Throwable) {
            "stationary"
        } finally {
            try {
                sm.unregisterListener(listener)
            } catch (_: Throwable) {
                // Ignore
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun getBestLastKnownLocation(): Location? {
        return try {
            val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return null
            val providers = LinkedHashSet<String>()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                providers.add(LocationManager.FUSED_PROVIDER)
            }
            providers.add(LocationManager.GPS_PROVIDER)
            providers.add(LocationManager.NETWORK_PROVIDER)
            providers.add(LocationManager.PASSIVE_PROVIDER)
            try {
                providers.addAll(lm.getProviders(true))
            } catch (_: Throwable) {
                // Ignore
            }

            var best: Location? = null
            for (provider in providers) {
                val loc = try {
                    lm.getLastKnownLocation(provider)
                } catch (_: SecurityException) {
                    null
                } catch (_: Throwable) {
                    null
                } ?: continue

                if (best == null) {
                    best = loc
                } else {
                    val timeDelta = loc.time - best.time
                    val isSignificantlyNewer = timeDelta > 2 * 60_000L
                    val isSignificantlyOlder = timeDelta < -2 * 60_000L
                    val isMoreAccurate = loc.hasAccuracy() &&
                        (!best.hasAccuracy() || loc.accuracy < best.accuracy)
                    if (isSignificantlyNewer || (!isSignificantlyOlder && isMoreAccurate)) {
                        best = loc
                    }
                }
            }
            best
        } catch (_: Throwable) {
            null
        }
    }

    private fun getInstalledNonSystemApps(): List<Map<String, Any?>> {
        return try {
            val pm = context.packageManager
            val apps = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getInstalledApplications(PackageManager.ApplicationInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getInstalledApplications(0)
            }

            apps.asSequence()
                .filter { info ->
                    (info.flags and ApplicationInfo.FLAG_SYSTEM) == 0 &&
                        info.packageName != context.packageName
                }
                .map { info ->
                    val label = try {
                        pm.getApplicationLabel(info)?.toString()?.trim()
                            ?.takeIf { it.isNotEmpty() } ?: info.packageName
                    } catch (_: Throwable) {
                        info.packageName
                    }
                    mapOf<String, Any?>(
                        "packageName" to info.packageName,
                        "appName" to label,
                        "category" to categorizeApp(info.packageName, label, info),
                    )
                }
                .sortedBy { (it["appName"] as? String)?.lowercase(Locale.US) ?: "" }
                .toList()
        } catch (_: Throwable) {
            emptyList()
        }
    }

    private fun getRecentUsageTop20(): List<Map<String, Any?>> {
        return try {
            val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
                ?: return emptyList()
            val now = System.currentTimeMillis()
            val start = now - 24L * 60L * 60L * 1000L
            val aggregated = usm.queryAndAggregateUsageStats(start, now) ?: return emptyList()

            aggregated.values.asSequence()
                .filter { it.totalTimeInForeground > 0L && it.packageName != context.packageName }
                .sortedByDescending { it.totalTimeInForeground }
                .take(20)
                .map { stat ->
                    mapOf<String, Any?>(
                        "packageName" to stat.packageName,
                        "appName" to resolveAppName(stat.packageName),
                        "totalForegroundMs" to stat.totalTimeInForeground,
                        "lastTimeUsedMs" to stat.lastTimeUsed,
                    )
                }
                .toList()
        } catch (_: Throwable) {
            emptyList()
        }
    }

    private fun resolveAppName(packageName: String): String {
        return try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getApplicationInfo(packageName, PackageManager.ApplicationInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(packageName, 0)
            }
            pm.getApplicationLabel(info)?.toString()?.trim()?.takeIf { it.isNotEmpty() }
                ?: packageName
        } catch (_: Throwable) {
            packageName
        }
    }

    private fun categorizeApp(packageName: String, appName: String, info: ApplicationInfo): String {
        val pkg = packageName.lowercase(Locale.US)
        val name = appName.lowercase(Locale.US)

        // Check food_delivery before travel_transport so Uber Eats doesn't match Uber
        if (matchesAny(pkg, name, FOOD_DELIVERY_KEYWORDS)) {
            return "food_delivery"
        }
        if (matchesAny(pkg, name, FINANCE_KEYWORDS)) {
            return "finance"
        }
        if (matchesAny(pkg, name, TRAVEL_TRANSPORT_KEYWORDS)) {
            return "travel_transport"
        }
        if (matchesAny(pkg, name, LUXURY_LIFESTYLE_KEYWORDS)) {
            return "luxury_lifestyle"
        }
        if (matchesAny(pkg, name, SHOPPING_KEYWORDS)) {
            return "shopping"
        }
        if (matchesAny(pkg, name, SOCIAL_KEYWORDS)) {
            return "social"
        }

        if (info.category == ApplicationInfo.CATEGORY_SOCIAL) {
            return "social"
        }

        return "other"
    }

    private fun matchesAny(pkg: String, name: String, keywords: List<String>): Boolean {
        for (kw in keywords) {
            if (pkg.contains(kw) || name.contains(kw)) {
                return true
            }
        }
        return false
    }

    companion object {
        private val FOOD_DELIVERY_KEYWORDS = listOf(
            "foodpanda", "ubercab.eats", "ubereats", "uber eats", "doordash", "deliveroo",
            "grubhub", "instacart", "starbucks", "mcdonald", "kfc", "pizzahut", "dominos",
            "mosburger", "sushiexpress", "dintaifung", "eatgether", "oddle", "nidin",
            "food", "delivery", "coffee", "cafe", "pizza", "burger", "restaurant",
            "外送", "美食", "點餐", "餐飲", "星巴克", "麥當勞",
        )

        private val FINANCE_KEYWORDS = listOf(
            "cathaybk", "cathay", "ctbc", "taishin", "richart", "linebank", "esun", "fubon",
            "sinopac", "dawho", "megabank", "firstbank", "hncb", "post.gov", "jkos", "jkopay",
            "linepay", "ipass", "easywallet", "easycard", "paypal", "revolut", "wise",
            "robinhood", "binance", "coinbase", "tradingview", "chase", "citibank", "hsbc",
            "amex", "dbs", "scb", "alipay", "futu", "ibkr", "mitake", "yuanta", "kgi",
            "bank", "wallet", "pay", "invest", "stock", "crypto", "finance", "credit",
            "broker", "insur", "銀行", "證券", "支付", "理財", "錢包", "街口", "玉山",
            "國泰", "中信", "富邦", "台新", "永豐", "兆豐",
        )

        private val TRAVEL_TRANSPORT_KEYWORDS = listOf(
            "ubercab", "uber", "lyft", "grab", "gojek", "55688", "taiwantaxi", "yoxi",
            "linetaxi", "findtaxi", "agoda", "booking", "airbnb", "expedia", "hotels.com",
            "trip.com", "ctrip", "klook", "kkday", "skyscanner", "kayak", "evaair",
            "chinaairlines", "starlux", "tigerair", "thsrc", "t-express", "tra.gov",
            "goshare", "wemo", "irent", "youbike", "flightradar", "tripadvisor", "marriott",
            "hilton", "hyatt", "ihg", "airline", "flight", "hotel", "taxi", "travel",
            "transit", "metro", "mrt", "高鐵", "台鐵", "訂房", "機票", "叫車", "旅遊",
            "航空", "計程車",
        )

        private val LUXURY_LIFESTYLE_KEYWORDS = listOf(
            "farfetch", "netaporter", "ssense", "louisvuitton", "gucci", "chanel", "hermes",
            "dior", "prada", "cartier", "rolex", "tiffany", "burberry", "balenciaga",
            "sephora", "teslamotors", "tesla", "porsche", "bmw", "mercedes", "lexus",
            "peloton", "equinox", "michelin", "resy", "opentable", "inline.app", "vivino",
            "luxury", "boutique", "jewelry", "golf", "yacht", "concierge", "精品", "名牌",
        )

        private val SHOPPING_KEYWORDS = listOf(
            "shopee", "momo", "pchome", "coupang", "ruten", "yahooshopping", "carousell",
            "pinkoi", "amazon", "taobao", "tmall", "aliexpress", "temu", "shein", "ebay",
            "rakuten", "uniqlo", "zara", "ikea", "poya", "watsons", "cosmed", "pxmart",
            "pxpay", "carrefour", "costco", "openpoint", "fami", "familymart", "books.com",
            "etmall", "friday.shopping", "shop", "store", "mall", "mart", "market", "outlet",
            "購物", "商城", "拍賣", "百貨", "蝦皮", "全聯", "康是美", "屈臣氏", "寶雅",
        )

        private val SOCIAL_KEYWORDS = listOf(
            "instagram", "facebook", "threads", "barcelona", "tiktok", "trill", "musically",
            "twitter", "jp.naver.line", "whatsapp", "telegram", "tencent.mm", "wechat",
            "discord", "reddit", "snapchat", "pinterest", "linkedin", "dcard", "moptt",
            "jpptt", "beptt", "plurk", "tinder", "bumble", "hinge", "coffeemeetsbagel",
            "omi", "weibo", "xingin.xhs", "xiaohongshu", "messenger", "signal", "viber",
            "social", "chat", "forum", "dating", "社群", "交友", "小紅書", "抖音",
        )
    }
}
