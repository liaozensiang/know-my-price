import CoreLocation
import CoreMotion
import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nativeChannel: FlutterMethodChannel?
  private var dnsEventChannel: FlutterEventChannel?
  private var nativeBridge: KmpNativeBridge?
  private let dnsStreamHandler = NoOpDnsEventStreamHandler()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let bridge = KmpNativeBridge()
    self.nativeBridge = bridge

    let methodChannel = FlutterMethodChannel(
      name: "com.knowmyprice.kmp/native",
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { [weak bridge] call, result in
      guard let bridge = bridge else {
        result(
          FlutterError(
            code: "UNAVAILABLE",
            message: "Native bridge is not initialized.",
            details: nil
          )
        )
        return
      }
      bridge.handle(call: call, result: result)
    }
    self.nativeChannel = methodChannel

    let eventChannel = FlutterEventChannel(
      name: "com.knowmyprice.kmp/dns_events",
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(dnsStreamHandler)
    self.dnsEventChannel = eventChannel
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    let handled = SharedFileInbox.shared.ingest(url: url)
    let superHandled = super.application(app, open: url, options: options)
    return handled || superHandled
  }
}

// MARK: - Thread-safe One-Shot Guard

private final class OneShotGate {
  private let lock = NSLock()
  private var consumed = false

  func tryConsume() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if consumed {
      return false
    }
    consumed = true
    return true
  }
}

// MARK: - No-op DNS Event Stream Handler (iOS uses App Privacy Report .ndjson import)

private final class NoOpDnsEventStreamHandler: NSObject, FlutterStreamHandler {
  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    return nil
  }
}

// MARK: - Shared File Inbox (Share Sheet / Open-In .ndjson, .json, .zip)

final class SharedFileInbox {
  static let shared = SharedFileInbox()

  private let lock = NSLock()
  private var pendingFilePath: String?

  private init() {}

  @discardableResult
  func ingest(url: URL) -> Bool {
    guard url.isFileURL else { return false }

    let didStartAccess = url.startAccessingSecurityScopedResource()
    defer {
      if didStartAccess {
        url.stopAccessingSecurityScopedResource()
      }
    }

    let fileManager = FileManager.default
    let inboxDir = fileManager.temporaryDirectory.appendingPathComponent(
      "kmp_shared_inbox",
      isDirectory: true
    )

    do {
      try fileManager.createDirectory(at: inboxDir, withIntermediateDirectories: true)
    } catch {
      return false
    }

    let rawName = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
    let safeName = rawName.isEmpty ? "shared_export.ndjson" : rawName
    let timestamp = Int(Date().timeIntervalSince1970)
    let destinationURL = inboxDir.appendingPathComponent("\(timestamp)_\(safeName)")

    var coordinationError: NSError?
    var copiedPath: String?

    let coordinator = NSFileCoordinator()
    coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) {
      coordinatedURL in
      do {
        if fileManager.fileExists(atPath: destinationURL.path) {
          try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: coordinatedURL, to: destinationURL)
        copiedPath = destinationURL.path
      } catch {
        copiedPath = nil
      }
    }

    if copiedPath == nil {
      do {
        if fileManager.fileExists(atPath: destinationURL.path) {
          try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: url, to: destinationURL)
        copiedPath = destinationURL.path
      } catch {
        return false
      }
    }

    guard let finalPath = copiedPath else { return false }

    lock.lock()
    pendingFilePath = finalPath
    lock.unlock()
    return true
  }

  func consumePendingFilePath() -> String? {
    lock.lock()
    defer { lock.unlock() }
    let path = pendingFilePath
    pendingFilePath = nil
    return path
  }
}

// MARK: - Main Native Bridge (Implements all 9 PlatformChannel methods)

private final class KmpNativeBridge: NSObject, CLLocationManagerDelegate {
  private let locationManager = CLLocationManager()
  private let motionActivityManager = CMMotionActivityManager()
  private let motionQueue: OperationQueue = {
    let queue = OperationQueue()
    queue.name = "com.knowmyprice.kmp.motion"
    queue.maxConcurrentOperationCount = 1
    return queue
  }()

  private let pathMonitor = NWPathMonitor()
  private let pathQueue = DispatchQueue(label: "com.knowmyprice.kmp.network_monitor")
  private let networkLock = NSLock()
  private var latestNetworkType: String?

  private var pendingLocationCallbacks: [UUID: (CLLocation?) -> Void] = [:]

  override init() {
    super.init()
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters

    pathMonitor.pathUpdateHandler = { [weak self] path in
      let networkType = KmpNativeBridge.classifyNetworkPath(path)
      self?.updateLatestNetworkType(networkType)
    }
    pathMonitor.start(queue: pathQueue)
  }

  deinit {
    pathMonitor.cancel()
  }

  func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPassiveDeviceSignals":
      getPassiveDeviceSignals(result: result)

    case "getActiveDeviceSignals":
      let args = call.arguments as? [String: Any]
      let requestPermissions = (args?["requestPermissions"] as? Bool) ?? false
      getActiveDeviceSignals(requestPermissions: requestPermissions, result: result)

    case "openUsageStatsSettings":
      result(false)

    case "openPrivateDnsSettings":
      result(false)

    case "startDnsVpn":
      result([
        "started": false,
        "reason": "unsupported_on_ios",
        "privateDnsMode": "unknown",
      ])

    case "stopDnsVpn":
      result(true)

    case "getDnsVpnStatus":
      result([
        "supported": false,
        "isRunning": false,
        "totalQueriesCaptured": 0,
        "privateDnsMode": "unknown",
      ])

    case "drainPendingDnsEvents":
      result([[String: Any]]())

    case "getPendingSharedFile":
      result(SharedFileInbox.shared.consumePendingFilePath())

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 2.1 getPassiveDeviceSignals (Level 0 - zero permission prompts)

  private func getPassiveDeviceSignals(result: @escaping FlutterResult) {
    let device = UIDevice.current
    device.isBatteryMonitoringEnabled = true

    let rawBattery = device.batteryLevel
    let batteryLevel: Int
    if rawBattery < 0 {
      batteryLevel = -1
    } else {
      batteryLevel = max(0, min(100, Int((rawBattery * 100.0).rounded())))
    }

    let isCharging = (device.batteryState == .charging || device.batteryState == .full)
    let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    let modelIdentifier = readHardwareIdentifier()
    let marketingModel = KmpNativeBridge.marketingName(for: modelIdentifier)
    let osVersion = "\(device.systemName) \(device.systemVersion)"

    let screen = currentScreen()
    let scale = Double(screen.scale)
    let screenWidthPx = Int((Double(screen.bounds.width) * scale).rounded())
    let screenHeightPx = Int((Double(screen.bounds.height) * scale).rounded())

    let fontScale = KmpNativeBridge.fontScale(
      for: UIApplication.shared.preferredContentSizeCategory
    )
    let isDarkMode = currentIsDarkMode()

    let totalMemoryMb = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
    let storage = readStorageCapacityGb()

    let timeZone = TimeZone.current
    let networkType = readNetworkType()

    let basePayload: [String: Any] = [
      "platform": "ios",
      "manufacturer": "Apple",
      "model": marketingModel,
      "modelIdentifier": modelIdentifier,
      "osVersion": osVersion,
      "batteryLevel": batteryLevel,
      "isCharging": isCharging,
      "isLowPowerMode": isLowPowerMode,
      "networkType": networkType,
      "carrierName": NSNull(),
      "locale": Locale.current.identifier,
      "timezone": timeZone.identifier,
      "timezoneOffsetMinutes": timeZone.secondsFromGMT() / 60,
      "screenWidthPx": screenWidthPx,
      "screenHeightPx": screenHeightPx,
      "devicePixelRatio": scale,
      "fontScale": fontScale,
      "isDarkMode": isDarkMode,
      "totalMemoryMb": totalMemoryMb,
      "totalStorageGb": storage.totalGb ?? NSNull(),
      "freeStorageGb": storage.freeGb ?? NSNull(),
      "motionState": "unknown",
      "privateDnsMode": "unknown",
      "capturedAtMs": KmpNativeBridge.nowEpochMs(),
    ]

    // Read motion state ONLY if already authorized — never trigger a system prompt at Level 0.
    guard CMMotionActivityManager.isActivityAvailable(),
      CMMotionActivityManager.authorizationStatus() == .authorized
    else {
      result(basePayload)
      return
    }

    let gate = OneShotGate()
    let finishOnce: (String) -> Void = { motionState in
      guard gate.tryConsume() else { return }
      DispatchQueue.main.async {
        var resolvedPayload = basePayload
        resolvedPayload["motionState"] = motionState
        resolvedPayload["capturedAtMs"] = KmpNativeBridge.nowEpochMs()
        result(resolvedPayload)
      }
    }

    let now = Date()
    let lookback = now.addingTimeInterval(-300)
    motionActivityManager.queryActivityStarting(from: lookback, to: now, to: motionQueue) {
      activities, error in
      if error != nil {
        finishOnce("unknown")
        return
      }
      let motionState = KmpNativeBridge.classifyMotion(activities?.last)
      finishOnce(motionState)
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      finishOnce("unknown")
    }
  }

  // MARK: - 2.2 getActiveDeviceSignals (Level 1 - Location when authorized)

  private func getActiveDeviceSignals(
    requestPermissions: Bool,
    result: @escaping FlutterResult
  ) {
    let status = currentLocationAuthorizationStatus()

    switch status {
    case .notDetermined:
      if requestPermissions {
        locationManager.requestWhenInUseAuthorization()
      }
      result(buildActiveSignalsPayload(locationGranted: false, location: nil))

    case .authorizedWhenInUse, .authorizedAlways:
      if let cached = locationManager.location,
        abs(cached.timestamp.timeIntervalSinceNow) < 60.0
      {
        result(buildActiveSignalsPayload(locationGranted: true, location: cached))
        return
      }

      let requestId = UUID()
      let gate = OneShotGate()
      let callback: (CLLocation?) -> Void = { [weak self] location in
        guard gate.tryConsume() else { return }
        self?.pendingLocationCallbacks.removeValue(forKey: requestId)
        let payload =
          self?.buildActiveSignalsPayload(locationGranted: true, location: location)
          ?? KmpNativeBridge.emptyActiveSignalsPayload(locationGranted: true)
        result(payload)
      }

      pendingLocationCallbacks[requestId] = callback
      locationManager.requestLocation()

      DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
        guard let self = self else { return }
        if let pending = self.pendingLocationCallbacks.removeValue(forKey: requestId) {
          pending(self.locationManager.location)
        }
      }

    case .denied, .restricted:
      result(buildActiveSignalsPayload(locationGranted: false, location: nil))

    @unknown default:
      result(buildActiveSignalsPayload(locationGranted: false, location: nil))
    }
  }

  private func buildActiveSignalsPayload(
    locationGranted: Bool,
    location: CLLocation?
  ) -> [String: Any] {
    let latitude: Any
    let longitude: Any
    let accuracy: Any
    let speed: Any

    if let loc = location {
      latitude = loc.coordinate.latitude
      longitude = loc.coordinate.longitude
      accuracy = loc.horizontalAccuracy >= 0 ? loc.horizontalAccuracy : NSNull()
      speed = loc.speed >= 0 ? loc.speed : NSNull()
    } else {
      latitude = NSNull()
      longitude = NSNull()
      accuracy = NSNull()
      speed = NSNull()
    }

    return [
      "locationPermissionGranted": locationGranted,
      "latitude": latitude,
      "longitude": longitude,
      "locationAccuracyMeters": accuracy,
      "speedMetersPerSec": speed,
      "usageStatsGranted": false,
      "installedApps": [[String: Any]](),
      "recentUsage": [[String: Any]](),
      "capturedAtMs": KmpNativeBridge.nowEpochMs(),
    ]
  }

  private static func emptyActiveSignalsPayload(locationGranted: Bool) -> [String: Any] {
    return [
      "locationPermissionGranted": locationGranted,
      "latitude": NSNull(),
      "longitude": NSNull(),
      "locationAccuracyMeters": NSNull(),
      "speedMetersPerSec": NSNull(),
      "usageStatsGranted": false,
      "installedApps": [[String: Any]](),
      "recentUsage": [[String: Any]](),
      "capturedAtMs": nowEpochMs(),
    ]
  }

  // MARK: - CLLocationManagerDelegate

  private func currentLocationAuthorizationStatus() -> CLAuthorizationStatus {
    if #available(iOS 14.0, *) {
      return locationManager.authorizationStatus
    } else {
      return CLLocationManager.authorizationStatus()
    }
  }

  @available(iOS 14.0, *)
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      manager.requestLocation()
    }
  }

  func locationManager(
    _ manager: CLLocationManager,
    didChangeAuthorization status: CLAuthorizationStatus
  ) {
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      manager.requestLocation()
    }
  }

  func locationManager(
    _ manager: CLLocationManager,
    didUpdateLocations locations: [CLLocation]
  ) {
    let latest = locations.last ?? manager.location
    resolvePendingLocationCallbacks(with: latest)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    resolvePendingLocationCallbacks(with: manager.location)
  }

  private func resolvePendingLocationCallbacks(with location: CLLocation?) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      let callbacks = Array(self.pendingLocationCallbacks.values)
      self.pendingLocationCallbacks.removeAll()
      for callback in callbacks {
        callback(location)
      }
    }
  }

  // MARK: - Signal Helpers

  private func updateLatestNetworkType(_ type: String) {
    networkLock.lock()
    latestNetworkType = type
    networkLock.unlock()
  }

  private func readNetworkType() -> String {
    networkLock.lock()
    let cached = latestNetworkType
    networkLock.unlock()
    if let cached = cached {
      return cached
    }
    return KmpNativeBridge.classifyNetworkPath(pathMonitor.currentPath)
  }

  private static func classifyNetworkPath(_ path: NWPath) -> String {
    guard path.status == .satisfied else {
      return "offline"
    }
    if path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet) {
      return "wifi"
    }
    if path.usesInterfaceType(.cellular) {
      return "cellular"
    }
    return "unknown"
  }

  private static func classifyMotion(_ activity: CMMotionActivity?) -> String {
    guard let activity = activity else { return "unknown" }
    if activity.automotive {
      return "in_vehicle"
    }
    if activity.walking || activity.running || activity.cycling {
      return "walking"
    }
    if activity.stationary {
      return "stationary"
    }
    return "unknown"
  }

  private func currentScreen() -> UIScreen {
    if let windowScene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first(where: { $0.activationState == .foregroundActive })
      ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
    {
      return windowScene.screen
    }
    return UIScreen.main
  }

  private func currentIsDarkMode() -> Bool {
    return currentScreen().traitCollection.userInterfaceStyle == .dark
  }

  private func readStorageCapacityGb() -> (totalGb: Int?, freeGb: Int?) {
    let homeURL = URL(fileURLWithPath: NSHomeDirectory())
    do {
      let values = try homeURL.resourceValues(forKeys: [
        .volumeTotalCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey,
      ])
      let totalGb = values.volumeTotalCapacity.map {
        Int((Double($0) / 1_000_000_000.0).rounded())
      }
      let freeBytes: Double?
      if let important = values.volumeAvailableCapacityForImportantUsage {
        freeBytes = Double(important)
      } else if let available = values.volumeAvailableCapacity {
        freeBytes = Double(available)
      } else {
        freeBytes = nil
      }
      let freeGb = freeBytes.map { Int(($0 / 1_000_000_000.0).rounded()) }
      return (totalGb, freeGb)
    } catch {
      return (nil, nil)
    }
  }

  private func readHardwareIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let machineMirror = Mirror(reflecting: systemInfo.machine)
    let identifier = machineMirror.children.reduce("") { partial, element in
      guard let value = element.value as? Int8, value != 0 else {
        return partial
      }
      return partial + String(UnicodeScalar(UInt8(bitPattern: value)))
    }
    if (identifier == "i386" || identifier == "x86_64" || identifier == "arm64"),
      let simIdentifier = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
      !simIdentifier.isEmpty
    {
      return simIdentifier
    }
    return identifier.isEmpty ? UIDevice.current.model : identifier
  }

  private static func fontScale(for category: UIContentSizeCategory) -> Double {
    switch category {
    case .extraSmall:
      return 0.82
    case .small:
      return 0.88
    case .medium:
      return 0.94
    case .large:
      return 1.0
    case .extraLarge:
      return 1.12
    case .extraExtraLarge:
      return 1.24
    case .extraExtraExtraLarge:
      return 1.35
    case .accessibilityMedium:
      return 1.60
    case .accessibilityLarge:
      return 1.90
    case .accessibilityExtraLarge:
      return 2.35
    case .accessibilityExtraExtraLarge:
      return 2.75
    case .accessibilityExtraExtraExtraLarge:
      return 3.10
    default:
      return 1.0
    }
  }

  private static func marketingName(for identifier: String) -> String {
    if let exact = iPhoneModelLookup[identifier] {
      return exact
    }
    if identifier.hasPrefix("iPhone18,") {
      return "iPhone 17 Series"
    }
    if identifier.hasPrefix("iPhone17,") {
      return "iPhone 16 Series"
    }
    if identifier.hasPrefix("iPad") {
      return "iPad (\(identifier))"
    }
    return identifier
  }

  private static func nowEpochMs() -> Int64 {
    return Int64((Date().timeIntervalSince1970 * 1000.0).rounded())
  }

  private static let iPhoneModelLookup: [String: String] = [
    // iPhone 11 / SE (2nd gen)
    "iPhone12,1": "iPhone 11",
    "iPhone12,3": "iPhone 11 Pro",
    "iPhone12,5": "iPhone 11 Pro Max",
    "iPhone12,8": "iPhone SE (2nd gen)",
    // iPhone 12 series
    "iPhone13,1": "iPhone 12 mini",
    "iPhone13,2": "iPhone 12",
    "iPhone13,3": "iPhone 12 Pro",
    "iPhone13,4": "iPhone 12 Pro Max",
    // iPhone 13 series / SE (3rd gen)
    "iPhone14,2": "iPhone 13 Pro",
    "iPhone14,3": "iPhone 13 Pro Max",
    "iPhone14,4": "iPhone 13 mini",
    "iPhone14,5": "iPhone 13",
    "iPhone14,6": "iPhone SE (3rd gen)",
    // iPhone 14 series
    "iPhone14,7": "iPhone 14",
    "iPhone14,8": "iPhone 14 Plus",
    "iPhone15,2": "iPhone 14 Pro",
    "iPhone15,3": "iPhone 14 Pro Max",
    // iPhone 15 series
    "iPhone15,4": "iPhone 15",
    "iPhone15,5": "iPhone 15 Plus",
    "iPhone16,1": "iPhone 15 Pro",
    "iPhone16,2": "iPhone 15 Pro Max",
    // iPhone 16 series
    "iPhone17,1": "iPhone 16 Pro",
    "iPhone17,2": "iPhone 16 Pro Max",
    "iPhone17,3": "iPhone 16",
    "iPhone17,4": "iPhone 16 Plus",
    "iPhone17,5": "iPhone 16e",
    // iPhone 17 series
    "iPhone18,1": "iPhone 17 Pro",
    "iPhone18,2": "iPhone 17 Pro Max",
    "iPhone18,3": "iPhone 17",
    "iPhone18,4": "iPhone 17 Air",
  ]
}
