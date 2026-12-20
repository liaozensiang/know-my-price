import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';

class DnsVpnStartResult {
  const DnsVpnStartResult({
    required this.started,
    required this.reason,
    required this.privateDnsMode,
  });

  final bool started;
  final String reason;
  final String privateDnsMode;
}

/// Abstract platform bridge implemented by MethodChannelNativeBridge (production)
/// and MockNativeBridge (Demo mode & unit/widget tests).
abstract class NativeBridge {
  Future<PassiveDeviceSignals> getPassiveDeviceSignals();

  Future<ActiveDeviceSignals> getActiveDeviceSignals({
    bool requestPermissions = false,
  });

  Future<bool> openUsageStatsSettings();

  Future<bool> openPrivateDnsSettings();

  Future<DnsVpnStartResult> startDnsVpn({String upstreamDns = '1.1.1.1'});

  Future<bool> stopDnsVpn();

  Future<DnsVpnStatus> getDnsVpnStatus();

  Future<List<DnsQueryEvent>> drainPendingDnsEvents();

  Stream<DnsQueryEvent> dnsEventStream();

  Future<String?> getPendingSharedFile();

  /// Optional, user-initiated IP geolocation lookup (disabled by default to remain 100% offline).
  Future<IpGeoEstimate?> fetchOptionalIpGeo();
}

class MethodChannelNativeBridge implements NativeBridge {
  MethodChannelNativeBridge({
    MethodChannel? methodChannel,
    EventChannel? dnsEventChannel,
  }) : _methodChannel =
           methodChannel ?? const MethodChannel('com.knowmyprice.kmp/native'),
       _dnsEventChannel =
           dnsEventChannel ??
           const EventChannel('com.knowmyprice.kmp/dns_events');

  final MethodChannel _methodChannel;
  final EventChannel _dnsEventChannel;
  Stream<DnsQueryEvent>? _cachedDnsStream;

  @override
  Future<PassiveDeviceSignals> getPassiveDeviceSignals() async {
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getPassiveDeviceSignals',
      );
      if (raw != null) {
        return PassiveDeviceSignals.fromMap(raw);
      }
    } on MissingPluginException {
      // Fall back gracefully on unsupported platforms (e.g., Linux desktop tests).
    }
    return _fallbackPassiveSignals();
  }

  @override
  Future<ActiveDeviceSignals> getActiveDeviceSignals({
    bool requestPermissions = false,
  }) async {
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getActiveDeviceSignals',
        {'requestPermissions': requestPermissions},
      );
      if (raw != null) {
        return ActiveDeviceSignals.fromMap(raw);
      }
    } on MissingPluginException {
      // Fallback
    }
    return ActiveDeviceSignals.empty();
  }

  @override
  Future<bool> openUsageStatsSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'openUsageStatsSettings',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> openPrivateDnsSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'openPrivateDnsSettings',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<DnsVpnStartResult> startDnsVpn({
    String upstreamDns = '1.1.1.1',
  }) async {
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'startDnsVpn',
        {'upstreamDns': upstreamDns},
      );
      return DnsVpnStartResult(
        started: (raw?['started'] as bool?) ?? false,
        reason: (raw?['reason'] as String?) ?? 'error',
        privateDnsMode: (raw?['privateDnsMode'] as String?) ?? 'unknown',
      );
    } on MissingPluginException {
      return const DnsVpnStartResult(
        started: false,
        reason: 'unsupported_platform',
        privateDnsMode: 'unknown',
      );
    }
  }

  @override
  Future<bool> stopDnsVpn() async {
    try {
      return await _methodChannel.invokeMethod<bool>('stopDnsVpn') ?? false;
    } on MissingPluginException {
      return true;
    }
  }

  @override
  Future<DnsVpnStatus> getDnsVpnStatus() async {
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getDnsVpnStatus',
      );
      if (raw != null) {
        return DnsVpnStatus.fromMap(raw);
      }
    } on MissingPluginException {
      // Fallback
    }
    return const DnsVpnStatus(
      supported: false,
      isRunning: false,
      totalQueriesCaptured: 0,
      privateDnsMode: 'unknown',
    );
  }

  @override
  Future<List<DnsQueryEvent>> drainPendingDnsEvents() async {
    try {
      final raw = await _methodChannel.invokeListMethod<dynamic>(
        'drainPendingDnsEvents',
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((e) => DnsQueryEvent.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Stream<DnsQueryEvent> dnsEventStream() {
    _cachedDnsStream ??= _dnsEventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map(
          (event) => DnsQueryEvent.fromMap(
            Map<String, dynamic>.from(event as Map),
          ),
        )
        .handleError((_) {});
    return _cachedDnsStream!;
  }

  @override
  Future<String?> getPendingSharedFile() async {
    try {
      return await _methodChannel.invokeMethod<String>('getPendingSharedFile');
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<IpGeoEstimate?> fetchOptionalIpGeo() async {
    try {
      final response = await http
          .get(Uri.parse('https://ipapi.co/json/'))
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return IpGeoEstimate(
        ip: (data['ip'] as String?) ?? 'unknown',
        city: data['city'] as String?,
        region: data['region'] as String?,
        country: data['country_name'] as String?,
        isp: data['org'] as String?,
        org: data['asn'] as String?,
        fetchedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  PassiveDeviceSignals _fallbackPassiveSignals() {
    final now = DateTime.now();
    return PassiveDeviceSignals(
      platform: Platform.operatingSystem,
      manufacturer: 'Generic',
      model: Platform.operatingSystemVersion,
      modelIdentifier: Platform.operatingSystem,
      osVersion: Platform.operatingSystemVersion,
      batteryLevel: -1,
      isCharging: false,
      isLowPowerMode: false,
      networkType: 'unknown',
      locale: Platform.localeName,
      timezone: now.timeZoneName,
      timezoneOffsetMinutes: now.timeZoneOffset.inMinutes,
      screenWidthPx: 0,
      screenHeightPx: 0,
      devicePixelRatio: 1.0,
      fontScale: 1.0,
      isDarkMode: false,
      motionState: MotionState.unknown,
      privateDnsMode: 'unknown',
      capturedAtMs: now.millisecondsSinceEpoch,
    );
  }
}

/// Rich deterministic demo/mock bridge for interactive previews and widget tests.
class MockNativeBridge implements NativeBridge {
  MockNativeBridge({this.simulateAndroid = true});

  final bool simulateAndroid;
  bool _vpnRunning = false;
  final _dnsController = StreamController<DnsQueryEvent>.broadcast();

  @override
  Future<PassiveDeviceSignals> getPassiveDeviceSignals() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return PassiveDeviceSignals(
      platform: simulateAndroid ? 'android' : 'ios',
      manufacturer: simulateAndroid ? 'Samsung' : 'Apple',
      model: simulateAndroid ? 'Galaxy S25 Ultra' : 'iPhone 16 Pro Max',
      modelIdentifier: simulateAndroid ? 'SM-S938B' : 'iPhone17,2',
      osVersion: simulateAndroid ? 'Android 15 (API 35)' : 'iOS 18.2',
      batteryLevel: 16,
      isCharging: false,
      isLowPowerMode: true,
      networkType: 'cellular_5g',
      carrierName: 'Chunghwa Telecom',
      locale: 'zh_TW',
      timezone: 'Asia/Taipei',
      timezoneOffsetMinutes: 480,
      screenWidthPx: 1320,
      screenHeightPx: 2868,
      devicePixelRatio: 3.0,
      fontScale: 1.0,
      isDarkMode: true,
      totalMemoryMb: simulateAndroid ? 12288 : 8192,
      totalStorageGb: 512,
      freeStorageGb: 184,
      motionState: MotionState.inVehicle,
      privateDnsMode: 'off',
      capturedAtMs: now,
    );
  }

  @override
  Future<ActiveDeviceSignals> getActiveDeviceSignals({
    bool requestPermissions = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return ActiveDeviceSignals(
      locationPermissionGranted: true,
      latitude: 25.033964,
      longitude: 121.564468,
      locationAccuracyMeters: 10.0,
      speedMetersPerSec: 11.4,
      usageStatsGranted: simulateAndroid,
      installedApps: simulateAndroid
          ? const [
              InstalledAppSummary(
                packageName: 'com.ubercab',
                appName: 'Uber',
                category: 'travel_transport',
              ),
              InstalledAppSummary(
                packageName: 'com.agoda.mobile.consumer',
                appName: 'Agoda',
                category: 'travel_transport',
              ),
              InstalledAppSummary(
                packageName: 'com.cathaybk.cube',
                appName: 'CUBE 國泰世華',
                category: 'finance',
              ),
              InstalledAppSummary(
                packageName: 'com.shopee.tw',
                appName: '蝦皮購物',
                category: 'shopping',
              ),
              InstalledAppSummary(
                packageName: 'com.ubercab.eats',
                appName: 'Uber Eats',
                category: 'food_delivery',
              ),
              InstalledAppSummary(
                packageName: 'com.starbucks.tw',
                appName: 'Starbucks TW',
                category: 'luxury_lifestyle',
              ),
            ]
          : const [],
      recentUsage: simulateAndroid
          ? [
              AppUsageSummary(
                packageName: 'com.shopee.tw',
                appName: '蝦皮購物',
                totalForegroundMs: 2400000,
                lastTimeUsedMs: now - 300000,
              ),
              AppUsageSummary(
                packageName: 'com.agoda.mobile.consumer',
                appName: 'Agoda',
                totalForegroundMs: 1620000,
                lastTimeUsedMs: now - 900000,
              ),
              AppUsageSummary(
                packageName: 'com.ubercab',
                appName: 'Uber',
                totalForegroundMs: 900000,
                lastTimeUsedMs: now - 1500000,
              ),
            ]
          : const [],
      capturedAtMs: now,
    );
  }

  @override
  Future<bool> openUsageStatsSettings() async => simulateAndroid;

  @override
  Future<bool> openPrivateDnsSettings() async => simulateAndroid;

  @override
  Future<DnsVpnStartResult> startDnsVpn({
    String upstreamDns = '1.1.1.1',
  }) async {
    if (!simulateAndroid) {
      return const DnsVpnStartResult(
        started: false,
        reason: 'unsupported_on_ios',
        privateDnsMode: 'unknown',
      );
    }
    _vpnRunning = true;
    return const DnsVpnStartResult(
      started: true,
      reason: 'ok',
      privateDnsMode: 'off',
    );
  }

  @override
  Future<bool> stopDnsVpn() async {
    _vpnRunning = false;
    return true;
  }

  @override
  Future<DnsVpnStatus> getDnsVpnStatus() async => DnsVpnStatus(
        supported: simulateAndroid,
        isRunning: _vpnRunning,
        totalQueriesCaptured: _vpnRunning ? 28 : 0,
        privateDnsMode: 'off',
      );

  @override
  Future<List<DnsQueryEvent>> drainPendingDnsEvents() async => const [];

  @override
  Stream<DnsQueryEvent> dnsEventStream() => _dnsController.stream;

  @override
  Future<String?> getPendingSharedFile() async => null;

  @override
  Future<IpGeoEstimate?> fetchOptionalIpGeo() async => IpGeoEstimate(
        ip: '203.0.113.42',
        city: 'Taipei',
        region: 'Taipei City',
        country: 'Taiwan',
        isp: 'Chunghwa Telecom Co., Ltd.',
        org: 'AS3462',
        fetchedAtMs: DateTime.now().millisecondsSinceEpoch,
      );

  void emitDemoDnsEvent(DnsQueryEvent event) {
    if (!_dnsController.isClosed) {
      _dnsController.add(event);
    }
  }

  void dispose() {
    _dnsController.close();
  }
}
