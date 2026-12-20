# Know My Price (`kmp`) PlatformChannel 契約規格

> 本規格為 **Flutter (`lib/core/platform/native_bridge.dart`)**、**Android Kotlin (`MainActivity.kt` + 相關 Service)** 與 **iOS Swift (`AppDelegate.swift` + 原生 Helper)** 之間的唯一定義。所有實作必須嚴格遵守方法名稱、回傳型別與鍵名。

---

## 1. Channel 名稱
- **MethodChannel**: `com.knowmyprice.kmp/native`
- **EventChannel (DNS 即時事件串流，Android 專用；iOS 可選擇不發送事件)**: `com.knowmyprice.kmp/dns_events`

---

## 2. MethodChannel 方法清單

### 2.1 `getPassiveDeviceSignals`（Level 0 零權限，Android & iOS 必須實作）
- **參數**: 無
- **回傳 `Map<String, dynamic>`**:
```json
{
  "platform": "android",            // "android" | "ios"
  "manufacturer": "Google",         // Android Build.MANUFACTURER / iOS "Apple"
  "model": "Pixel 9 Pro",           // 商業名稱或機型名稱
  "modelIdentifier": "Pixel 9 Pro", // Android Build.MODEL / iOS utsname.machine 如 "iPhone17,1"
  "osVersion": "Android 15 (API 35)",
  "batteryLevel": 42,               // 0..100, 未知為 -1
  "isCharging": false,              // bool
  "isLowPowerMode": false,          // bool
  "networkType": "cellular_5g",     // "wifi" | "cellular_5g" | "cellular_4g" | "cellular" | "offline" | "unknown"
  "carrierName": "Chunghwa Telecom",// String?, 無法取得時 null
  "locale": "zh_TW",
  "timezone": "Asia/Taipei",
  "timezoneOffsetMinutes": 480,     // int
  "screenWidthPx": 1280,            // int
  "screenHeightPx": 2856,           // int
  "devicePixelRatio": 3.0,          // double
  "fontScale": 1.0,                 // double
  "isDarkMode": true,               // bool
  "totalMemoryMb": 12288,           // int?
  "totalStorageGb": 256,            // int?
  "freeStorageGb": 98,              // int?
  "motionState": "stationary",      // "stationary" | "walking" | "in_vehicle" | "unknown"
  "privateDnsMode": "off",          // Android: "off" | "opportunistic" | "strict" | "unknown"; iOS: "unknown"
  "capturedAtMs": 1766216000000     // int (epoch ms)
}
```

### 2.2 `getActiveDeviceSignals`（Level 1 授權訊號，Android & iOS 必須實作）
- **參數**: `{ "requestPermissions": bool }`（`false` 時只回傳已授權項目，不主動跳窗；`true` 時請求定位等權限）
- **回傳 `Map<String, dynamic>`**:
```json
{
  "locationPermissionGranted": true,
  "latitude": 25.0330,              // double?, 未授權時 null
  "longitude": 121.5654,            // double?, 未授權時 null
  "locationAccuracyMeters": 12.5,   // double?
  "speedMetersPerSec": 0.0,         // double?
  "usageStatsGranted": false,       // Android UsageStats 權限狀態；iOS 固定 false
  "installedApps": [                // Android 已安裝非系統 App 摘要；iOS 回傳空陣列 []
    {
      "packageName": "com.ubercab",
      "appName": "Uber",
      "category": "travel_transport" // "finance" | "travel_transport" | "shopping" | "luxury_lifestyle" | "food_delivery" | "social" | "other"
    }
  ],
  "recentUsage": [                  // Android 過去 24 小時前 20 名活躍 App；iOS 回傳空陣列 []
    {
      "packageName": "com.ubercab",
      "appName": "Uber",
      "totalForegroundMs": 1800000,
      "lastTimeUsedMs": 1766215000000
    }
  ],
  "capturedAtMs": 1766216000000
}
```

### 2.3 `openUsageStatsSettings`（Android 專用；iOS 回傳 `false`）
- **參數**: 無
- **功能**: 導引 Android 使用者開啟「使用情況存取權（`ACTION_USAGE_ACCESS_SETTINGS`）」頁面。
- **回傳**: `bool`（是否成功開啟設定頁）

### 2.4 `openPrivateDnsSettings`（Android 專用；iOS 回傳 `false`）
- **參數**: 無
- **功能**: 導引 Android 使用者開啟網路設定頁（以便暫時關閉私人 DNS）。
- **回傳**: `bool`

### 2.5 `startDnsVpn`（Android DNS-only `VpnService`；iOS 回傳 `{"started": false, "reason": "unsupported_on_ios"}`）
- **參數**: `{ "upstreamDns": "1.1.1.1" }`（預設 `"1.1.1.1"`）
- **功能**:
  1. 若尚未取得 VPN 同意，透過 `VpnService.prepare(context)` 跳出系統確認視窗並等待結果。
  2. 啟動前景 `DnsMonitorVpnService`，僅路由虛擬 DNS IP（`10.0.0.2/32`），攔截 UDP/53 查詢、解析網域、轉發上游並透過 `EventChannel` (`com.knowmyprice.kmp/dns_events`) 及內部緩衝區回報事件。
- **回傳 `Map<String, dynamic>`**:
```json
{
  "started": true,
  "reason": "ok",                   // "ok" | "permission_denied" | "unsupported_on_ios" | "error"
  "privateDnsMode": "off"
}
```

### 2.6 `stopDnsVpn`（Android 專用；iOS 回傳 `true`）
- **參數**: 無
- **回傳**: `bool`

### 2.7 `getDnsVpnStatus`（Android & iOS 必須實作）
- **參數**: 無
- **回傳 `Map<String, dynamic>`**:
```json
{
  "supported": true,                // Android: true, iOS: false
  "isRunning": false,
  "totalQueriesCaptured": 42,
  "privateDnsMode": "off"
}
```

### 2.8 `drainPendingDnsEvents`（Android 專用；iOS 回傳 `[]`）
- **參數**: 無
- **功能**: 取出並清空 `DnsMonitorVpnService` 在背景期間緩存的 DNS 查詢事件（避免 App 在背景時 EventChannel 斷線遺失紀錄）。
- **回傳**: `List<Map<String, dynamic>>`（每筆格式同下方 EventChannel 事件）。

### 2.9 `getPendingSharedFile`（iOS Share Sheet / 外部開啟檔案用；Android 可選擇實作或回傳 `null`）
- **參數**: 無
- **功能**: 若使用者從 iOS「設定 → App 隱私權報告 → 分享」直接把 `.ndjson` 檔送到 Know My Price，回傳該檔案暫存路徑並清空待處理狀態。
- **回傳**: `String?`（檔案絕對路徑，若無則 `null`）

---

## 3. EventChannel: `com.knowmyprice.kmp/dns_events` 事件格式
每攔截到一筆 DNS 查詢即推送一個 `Map<String, dynamic>`：
```json
{
  "domain": "analytics.tiktok.com",
  "queryType": "A",                 // "A" | "AAAA" | "HTTPS" | "OTHER"
  "timestampMs": 1766216001234,
  "foregroundAppHint": "com.ss.android.ugc.trill" // String? 若有 UsageStats 權限則帶入當時最近前景 App，否則 null
}
```
