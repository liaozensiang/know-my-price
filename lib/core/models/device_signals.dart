// Shared immutable models for Module A: Passive & Active Device Signals.

enum MotionState {
  stationary,
  walking,
  inVehicle,
  unknown;

  static MotionState fromWire(String? raw) {
    switch (raw) {
      case 'stationary':
        return MotionState.stationary;
      case 'walking':
        return MotionState.walking;
      case 'in_vehicle':
        return MotionState.inVehicle;
      default:
        return MotionState.unknown;
    }
  }

  String get labelZh {
    switch (this) {
      case MotionState.stationary:
        return '靜止中';
      case MotionState.walking:
        return '步行移動';
      case MotionState.inVehicle:
        return '乘車／高速移動';
      case MotionState.unknown:
        return '未知';
    }
  }
}

class PassiveDeviceSignals {
  const PassiveDeviceSignals({
    required this.platform,
    required this.manufacturer,
    required this.model,
    required this.modelIdentifier,
    required this.osVersion,
    required this.batteryLevel,
    required this.isCharging,
    required this.isLowPowerMode,
    required this.networkType,
    this.carrierName,
    required this.locale,
    required this.timezone,
    required this.timezoneOffsetMinutes,
    required this.screenWidthPx,
    required this.screenHeightPx,
    required this.devicePixelRatio,
    required this.fontScale,
    required this.isDarkMode,
    this.totalMemoryMb,
    this.totalStorageGb,
    this.freeStorageGb,
    required this.motionState,
    required this.privateDnsMode,
    required this.capturedAtMs,
  });

  final String platform;
  final String manufacturer;
  final String model;
  final String modelIdentifier;
  final String osVersion;
  final int batteryLevel;
  final bool isCharging;
  final bool isLowPowerMode;
  final String networkType;
  final String? carrierName;
  final String locale;
  final String timezone;
  final int timezoneOffsetMinutes;
  final int screenWidthPx;
  final int screenHeightPx;
  final double devicePixelRatio;
  final double fontScale;
  final bool isDarkMode;
  final int? totalMemoryMb;
  final int? totalStorageGb;
  final int? freeStorageGb;
  final MotionState motionState;
  final String privateDnsMode;
  final int capturedAtMs;

  factory PassiveDeviceSignals.fromMap(Map<String, dynamic> map) {
    return PassiveDeviceSignals(
      platform: (map['platform'] as String?) ?? 'unknown',
      manufacturer: (map['manufacturer'] as String?) ?? 'Unknown',
      model: (map['model'] as String?) ?? 'Unknown',
      modelIdentifier: (map['modelIdentifier'] as String?) ?? 'Unknown',
      osVersion: (map['osVersion'] as String?) ?? 'Unknown',
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? -1,
      isCharging: (map['isCharging'] as bool?) ?? false,
      isLowPowerMode: (map['isLowPowerMode'] as bool?) ?? false,
      networkType: (map['networkType'] as String?) ?? 'unknown',
      carrierName: map['carrierName'] as String?,
      locale: (map['locale'] as String?) ?? 'unknown',
      timezone: (map['timezone'] as String?) ?? 'UTC',
      timezoneOffsetMinutes:
          (map['timezoneOffsetMinutes'] as num?)?.toInt() ?? 0,
      screenWidthPx: (map['screenWidthPx'] as num?)?.toInt() ?? 0,
      screenHeightPx: (map['screenHeightPx'] as num?)?.toInt() ?? 0,
      devicePixelRatio: (map['devicePixelRatio'] as num?)?.toDouble() ?? 1.0,
      fontScale: (map['fontScale'] as num?)?.toDouble() ?? 1.0,
      isDarkMode: (map['isDarkMode'] as bool?) ?? false,
      totalMemoryMb: (map['totalMemoryMb'] as num?)?.toInt(),
      totalStorageGb: (map['totalStorageGb'] as num?)?.toInt(),
      freeStorageGb: (map['freeStorageGb'] as num?)?.toInt(),
      motionState: MotionState.fromWire(map['motionState'] as String?),
      privateDnsMode: (map['privateDnsMode'] as String?) ?? 'unknown',
      capturedAtMs:
          (map['capturedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toMap() => {
        'platform': platform,
        'manufacturer': manufacturer,
        'model': model,
        'modelIdentifier': modelIdentifier,
        'osVersion': osVersion,
        'batteryLevel': batteryLevel,
        'isCharging': isCharging,
        'isLowPowerMode': isLowPowerMode,
        'networkType': networkType,
        'carrierName': carrierName,
        'locale': locale,
        'timezone': timezone,
        'timezoneOffsetMinutes': timezoneOffsetMinutes,
        'screenWidthPx': screenWidthPx,
        'screenHeightPx': screenHeightPx,
        'devicePixelRatio': devicePixelRatio,
        'fontScale': fontScale,
        'isDarkMode': isDarkMode,
        'totalMemoryMb': totalMemoryMb,
        'totalStorageGb': totalStorageGb,
        'freeStorageGb': freeStorageGb,
        'motionState': motionState.name,
        'privateDnsMode': privateDnsMode,
        'capturedAtMs': capturedAtMs,
      };
}

class InstalledAppSummary {
  const InstalledAppSummary({
    required this.packageName,
    required this.appName,
    required this.category,
  });

  final String packageName;
  final String appName;
  final String category;

  factory InstalledAppSummary.fromMap(Map<String, dynamic> map) {
    return InstalledAppSummary(
      packageName: (map['packageName'] as String?) ?? '',
      appName: (map['appName'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'other',
    );
  }

  Map<String, dynamic> toMap() => {
        'packageName': packageName,
        'appName': appName,
        'category': category,
      };
}

class AppUsageSummary {
  const AppUsageSummary({
    required this.packageName,
    required this.appName,
    required this.totalForegroundMs,
    required this.lastTimeUsedMs,
  });

  final String packageName;
  final String appName;
  final int totalForegroundMs;
  final int lastTimeUsedMs;

  factory AppUsageSummary.fromMap(Map<String, dynamic> map) {
    return AppUsageSummary(
      packageName: (map['packageName'] as String?) ?? '',
      appName: (map['appName'] as String?) ?? '',
      totalForegroundMs: (map['totalForegroundMs'] as num?)?.toInt() ?? 0,
      lastTimeUsedMs: (map['lastTimeUsedMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'packageName': packageName,
        'appName': appName,
        'totalForegroundMs': totalForegroundMs,
        'lastTimeUsedMs': lastTimeUsedMs,
      };
}

class ActiveDeviceSignals {
  const ActiveDeviceSignals({
    required this.locationPermissionGranted,
    this.latitude,
    this.longitude,
    this.locationAccuracyMeters,
    this.speedMetersPerSec,
    required this.usageStatsGranted,
    this.installedApps = const [],
    this.recentUsage = const [],
    required this.capturedAtMs,
  });

  final bool locationPermissionGranted;
  final double? latitude;
  final double? longitude;
  final double? locationAccuracyMeters;
  final double? speedMetersPerSec;
  final bool usageStatsGranted;
  final List<InstalledAppSummary> installedApps;
  final List<AppUsageSummary> recentUsage;
  final int capturedAtMs;

  factory ActiveDeviceSignals.empty() => ActiveDeviceSignals(
        locationPermissionGranted: false,
        usageStatsGranted: false,
        capturedAtMs: DateTime.now().millisecondsSinceEpoch,
      );

  factory ActiveDeviceSignals.fromMap(Map<String, dynamic> map) {
    final rawApps = (map['installedApps'] as List?) ?? const [];
    final rawUsage = (map['recentUsage'] as List?) ?? const [];
    return ActiveDeviceSignals(
      locationPermissionGranted:
          (map['locationPermissionGranted'] as bool?) ?? false,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      locationAccuracyMeters:
          (map['locationAccuracyMeters'] as num?)?.toDouble(),
      speedMetersPerSec: (map['speedMetersPerSec'] as num?)?.toDouble(),
      usageStatsGranted: (map['usageStatsGranted'] as bool?) ?? false,
      installedApps: rawApps
          .whereType<Map>()
          .map(
            (e) => InstalledAppSummary.fromMap(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
      recentUsage: rawUsage
          .whereType<Map>()
          .map(
            (e) => AppUsageSummary.fromMap(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
      capturedAtMs:
          (map['capturedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class IpGeoEstimate {
  const IpGeoEstimate({
    required this.ip,
    this.city,
    this.region,
    this.country,
    this.isp,
    this.org,
    required this.fetchedAtMs,
  });

  final String ip;
  final String? city;
  final String? region;
  final String? country;
  final String? isp;
  final String? org;
  final int fetchedAtMs;
}

class DeviceSnapshot {
  const DeviceSnapshot({
    required this.passive,
    this.active,
    this.ipGeo,
  });

  final PassiveDeviceSignals passive;
  final ActiveDeviceSignals? active;
  final IpGeoEstimate? ipGeo;
}
