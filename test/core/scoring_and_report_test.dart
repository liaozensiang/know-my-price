import 'package:flutter_test/flutter_test.dart';
import 'package:know_my_price/core/demo/demo_data_factory.dart';
import 'package:know_my_price/core/models/models.dart';
import 'package:know_my_price/core/report/report_exporter.dart';
import 'package:know_my_price/core/scoring/device_fingerprint_service.dart';
import 'package:know_my_price/core/scoring/pricing_scoring_engine.dart';

void main() {
  // Deterministic timestamps with Asia/Taipei (+480 min) offset:
  // 2026-03-15 23:30 Asia/Taipei == 2026-03-15 15:30 UTC
  final lateNightTaipeiMs = DateTime.utc(2026, 3, 15, 15, 30).millisecondsSinceEpoch;
  // 2026-03-15 14:15 Asia/Taipei == 2026-03-15 06:15 UTC
  final offPeakTaipeiMs = DateTime.utc(2026, 3, 15, 6, 15).millisecondsSinceEpoch;

  PassiveDeviceSignals buildFlagshipUrgentPassive() {
    return PassiveDeviceSignals(
      platform: 'ios',
      manufacturer: 'Apple',
      model: 'iPhone 16 Pro Max',
      modelIdentifier: 'iPhone17,2',
      osVersion: '18.3.1',
      batteryLevel: 14,
      isCharging: false,
      isLowPowerMode: true,
      networkType: '5g',
      carrierName: 'Chunghwa Telecom',
      locale: 'zh_TW',
      timezone: 'Asia/Taipei',
      timezoneOffsetMinutes: 480,
      screenWidthPx: 1320,
      screenHeightPx: 2868,
      devicePixelRatio: 3.0,
      fontScale: 1.15,
      isDarkMode: true,
      totalMemoryMb: 12288,
      totalStorageGb: 512,
      freeStorageGb: 210,
      motionState: MotionState.inVehicle,
      privateDnsMode: 'off',
      capturedAtMs: lateNightTaipeiMs,
    );
  }

  PassiveDeviceSignals buildBudgetRelaxedPassive() {
    return PassiveDeviceSignals(
      platform: 'android',
      manufacturer: 'Xiaomi',
      model: 'Redmi 13C',
      modelIdentifier: '23100RN82L',
      osVersion: '14',
      batteryLevel: 88,
      isCharging: true,
      isLowPowerMode: false,
      networkType: 'wifi',
      carrierName: null,
      locale: 'zh_TW',
      timezone: 'Asia/Taipei',
      timezoneOffsetMinutes: 480,
      screenWidthPx: 720,
      screenHeightPx: 1600,
      devicePixelRatio: 2.0,
      fontScale: 1.0,
      isDarkMode: false,
      totalMemoryMb: 4096,
      totalStorageGb: 64,
      freeStorageGb: 22,
      motionState: MotionState.stationary,
      privateDnsMode: 'strict',
      capturedAtMs: offPeakTaipeiMs,
    );
  }

  group('Sha256DeviceFingerprintService', () {
    const service = Sha256DeviceFingerprintService();

    test('computes deterministic 64-char SHA-256 hash independent of volatile state', () {
      final base = buildFlagshipUrgentPassive();
      final volatileChanged = PassiveDeviceSignals(
        platform: base.platform,
        manufacturer: base.manufacturer,
        model: base.model,
        modelIdentifier: base.modelIdentifier,
        osVersion: base.osVersion,
        batteryLevel: 99,
        isCharging: true,
        isLowPowerMode: false,
        networkType: 'wifi',
        carrierName: base.carrierName,
        locale: base.locale,
        timezone: base.timezone,
        timezoneOffsetMinutes: base.timezoneOffsetMinutes,
        screenWidthPx: base.screenWidthPx,
        screenHeightPx: base.screenHeightPx,
        devicePixelRatio: base.devicePixelRatio,
        fontScale: base.fontScale,
        isDarkMode: base.isDarkMode,
        totalMemoryMb: base.totalMemoryMb,
        totalStorageGb: base.totalStorageGb,
        freeStorageGb: 50,
        motionState: MotionState.stationary,
        privateDnsMode: 'strict',
        capturedAtMs: offPeakTaipeiMs,
      );

      final fp1 = service.compute(base);
      final fp2 = service.compute(volatileChanged);

      expect(fp1.sha256Hash.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(fp1.sha256Hash), isTrue);
      expect(fp1.sha256Hash, equals(fp2.sha256Hash));
      expect(fp1.estimatedEntropyBits, equals(fp2.estimatedEntropyBits));
      expect(fp1.contributingSignals.keys, containsAll([
        'platform',
        'manufacturer',
        'modelIdentifier',
        'osVersion',
        'screenPx',
        'pixelRatio',
        'locale',
        'timezone',
        'fontScale',
        'darkMode',
        'totalMemoryMb',
        'totalStorageGb',
        'carrierName',
      ]));
    });

    test('changes hash when a stable passive signal changes and classifies entropy tiers', () {
      final fullSignals = buildFlagshipUrgentPassive();
      final fullFp = service.compute(fullSignals);
      expect(fullFp.estimatedEntropyBits, greaterThanOrEqualTo(22.0));
      expect(
        fullFp.uniquenessTier,
        equals(Sha256DeviceFingerprintService.tierVeryHigh),
      );

      final modifiedModel = PassiveDeviceSignals(
        platform: fullSignals.platform,
        manufacturer: fullSignals.manufacturer,
        model: 'iPhone 16 Pro',
        modelIdentifier: 'iPhone17,1',
        osVersion: fullSignals.osVersion,
        batteryLevel: fullSignals.batteryLevel,
        isCharging: fullSignals.isCharging,
        isLowPowerMode: fullSignals.isLowPowerMode,
        networkType: fullSignals.networkType,
        carrierName: fullSignals.carrierName,
        locale: fullSignals.locale,
        timezone: fullSignals.timezone,
        timezoneOffsetMinutes: fullSignals.timezoneOffsetMinutes,
        screenWidthPx: fullSignals.screenWidthPx,
        screenHeightPx: fullSignals.screenHeightPx,
        devicePixelRatio: fullSignals.devicePixelRatio,
        fontScale: fullSignals.fontScale,
        isDarkMode: fullSignals.isDarkMode,
        totalMemoryMb: fullSignals.totalMemoryMb,
        totalStorageGb: fullSignals.totalStorageGb,
        motionState: fullSignals.motionState,
        privateDnsMode: fullSignals.privateDnsMode,
        capturedAtMs: fullSignals.capturedAtMs,
      );
      expect(
        service.compute(modifiedModel).sha256Hash,
        isNot(equals(fullFp.sha256Hash)),
      );

      // Minimal / generic device should fall into moderate tier
      final sparse = PassiveDeviceSignals(
        platform: 'android',
        manufacturer: 'unknown',
        model: 'Generic',
        modelIdentifier: 'emulator',
        osVersion: 'unknown',
        batteryLevel: 50,
        isCharging: false,
        isLowPowerMode: false,
        networkType: 'wifi',
        locale: 'en_US',
        timezone: 'unknown',
        timezoneOffsetMinutes: 0,
        screenWidthPx: 0,
        screenHeightPx: 0,
        devicePixelRatio: 1.0,
        fontScale: 1.0,
        isDarkMode: false,
        motionState: MotionState.unknown,
        privateDnsMode: 'unknown',
        capturedAtMs: offPeakTaipeiMs,
      );
      final sparseFp = service.compute(sparse);
      expect(sparseFp.estimatedEntropyBits, lessThan(16.0));
      expect(
        sparseFp.uniquenessTier,
        equals(Sha256DeviceFingerprintService.tierModerate),
      );
    });
  });

  group('ExplainablePricingScoringEngine', () {
    const engine = ExplainablePricingScoringEngine();

    test('flagship + low battery + cellular + moving scores much higher than budget + charged + wifi + stationary', () {
      final highReport = engine.evaluate(
        device: DeviceSnapshot(passive: buildFlagshipUrgentPassive()),
      );
      final lowReport = engine.evaluate(
        device: DeviceSnapshot(passive: buildBudgetRelaxedPassive()),
      );

      expect(highReport.affluence.score, greaterThan(lowReport.affluence.score + 40));
      expect(highReport.urgency.score, greaterThan(lowReport.urgency.score + 50));
      expect(highReport.overallRiskScore, greaterThan(lowReport.overallRiskScore + 30));
    });

    test('handles partial data (Level 0 passive only) cleanly with valid ranges and tips', () {
      final report = engine.evaluate(
        device: DeviceSnapshot(passive: buildBudgetRelaxedPassive()),
      );

      expect(report.overallRiskScore, inInclusiveRange(0, 100));
      for (final dim in report.dimensions) {
        expect(dim.score, inInclusiveRange(0, 100));
        expect(dim.evidences, isNotEmpty);
        expect(dim.evidences.every((e) => e.sourceModule == 'A'), isTrue);
      }
      expect(report.personaHeadline, isNotEmpty);
      expect(report.personaNarrative, contains('模組 B'));
      expect(report.actionableTips.length, inInclusiveRange(4, 6));
      expect(report.isDemoData, isFalse);
    });

    test('full 3-layer data with DemoDataFactory yields rich evidences from modules A, B, and C', () {
      final active = ActiveDeviceSignals(
        locationPermissionGranted: true,
        latitude: 25.0330,
        longitude: 121.5654,
        locationAccuracyMeters: 12.0,
        speedMetersPerSec: 11.5,
        usageStatsGranted: true,
        installedApps: const [
          InstalledAppSummary(
            packageName: 'com.cathaybk.mymobibank',
            appName: 'CUBE',
            category: 'finance',
          ),
          InstalledAppSummary(
            packageName: 'com.agoda.mobile.consumer',
            appName: 'Agoda',
            category: 'travel_transport',
          ),
          InstalledAppSummary(
            packageName: 'com.ubercab',
            appName: 'Uber',
            category: 'travel_transport',
          ),
          InstalledAppSummary(
            packageName: 'com.farfetch.app',
            appName: 'Farfetch',
            category: 'luxury_lifestyle',
          ),
          InstalledAppSummary(
            packageName: 'com.ubercab.eats',
            appName: 'Uber Eats',
            category: 'food_delivery',
          ),
        ],
        recentUsage: [
          AppUsageSummary(
            packageName: 'com.ubercab',
            appName: 'Uber',
            totalForegroundMs: 8 * 60 * 1000,
            lastTimeUsedMs: lateNightTaipeiMs - 10 * 60 * 1000,
          ),
          AppUsageSummary(
            packageName: 'com.agoda.mobile.consumer',
            appName: 'Agoda',
            totalForegroundMs: 12 * 60 * 1000,
            lastTimeUsedMs: lateNightTaipeiMs - 20 * 60 * 1000,
          ),
        ],
        capturedAtMs: lateNightTaipeiMs,
      );

      final trackerAudit = DemoDataFactory.createDemoTrackerAudit(
        nowMs: lateNightTaipeiMs,
      );
      final cloudProfile = DemoDataFactory.createDemoCloudProfile(
        nowMs: lateNightTaipeiMs,
      );

      final report = engine.evaluate(
        device: DeviceSnapshot(
          passive: buildFlagshipUrgentPassive(),
          active: active,
        ),
        trackerAudit: trackerAudit,
        cloudProfile: cloudProfile,
        isDemoData: true,
      );

      final allEvidences = [
        ...report.affluence.evidences,
        ...report.urgency.evidences,
        ...report.exposure.evidences,
      ];
      final modulesPresent = allEvidences.map((e) => e.sourceModule).toSet();

      expect(modulesPresent, containsAll(['A', 'B', 'C']));
      expect(report.isDemoData, isTrue);
      expect(report.overallRiskScore, greaterThanOrEqualTo(75));
      expect(report.exposure.score, greaterThanOrEqualTo(75));
      expect(report.affluence.score, greaterThanOrEqualTo(75));
      expect(report.urgency.score, greaterThanOrEqualTo(75));
      expect(report.personaHeadline, equals('高消費力・急迫移動型高溢價目標'));
      expect(report.actionableTips.length, inInclusiveRange(4, 6));
      expect(
        report.actionableTips.any((t) => t.contains('Off-Meta')),
        isTrue,
      );
    });
  });

  group('DefaultReportExporter', () {
    const engine = ExplainablePricingScoringEngine();
    const exporter = DefaultReportExporter();

    test('exports complete Traditional Chinese Markdown and offline HTML with XSS escaping', () {
      const xssPayload = '<script>alert("xss")</script> & \'quote\'';
      final passiveWithXss = PassiveDeviceSignals(
        platform: 'ios',
        manufacturer: 'Apple',
        model: 'iPhone 16 Pro Max $xssPayload',
        modelIdentifier: 'iPhone17,2',
        osVersion: '18.3.1',
        batteryLevel: 15,
        isCharging: false,
        isLowPowerMode: true,
        networkType: '5g',
        carrierName: 'Carrier & <Test>',
        locale: 'zh_TW',
        timezone: 'Asia/Taipei',
        timezoneOffsetMinutes: 480,
        screenWidthPx: 1320,
        screenHeightPx: 2868,
        devicePixelRatio: 3.0,
        fontScale: 1.0,
        isDarkMode: true,
        totalMemoryMb: 12288,
        totalStorageGb: 512,
        motionState: MotionState.inVehicle,
        privateDnsMode: 'off',
        capturedAtMs: lateNightTaipeiMs,
      );

      final device = DeviceSnapshot(passive: passiveWithXss);
      final trackerAudit = DemoDataFactory.createDemoTrackerAudit(
        nowMs: lateNightTaipeiMs,
      );
      final cloudProfile = DemoDataFactory.createDemoCloudProfile(
        nowMs: lateNightTaipeiMs,
      );
      final report = engine.evaluate(
        device: device,
        trackerAudit: trackerAudit,
        cloudProfile: cloudProfile,
        isDemoData: true,
      );

      final md = exporter.toMarkdown(
        report,
        device: device,
        trackerAudit: trackerAudit,
        cloudProfile: cloudProfile,
      );
      expect(md, contains('# Know My Price — 動態定價個人畫像稽核報告'));
      expect(md, contains('## 1. 總覽摘要'));
      expect(md, contains('## 2. 零權限裝置指紋與資訊熵'));
      expect(md, contains('## 3. 三大維度拆解與透明證據'));
      expect(md, contains('## 4. 網路追蹤實體稽核（模組 B）'));
      expect(md, contains('## 5. 雲端資料匯出亮點（模組 C）'));
      expect(md, contains('## 6. 個人化防護與抗動態定價建議'));
      expect(md, contains(report.fingerprint.sha256Hash));
      expect(md, contains('Criteo'));
      expect(md, contains('Shopee 蝦皮購物'));

      final html = exporter.toHtml(
        report,
        device: device,
        trackerAudit: trackerAudit,
        cloudProfile: cloudProfile,
      );
      expect(html, startsWith('<!DOCTYPE html>'));
      expect(html, contains('<html lang="zh-Hant">'));
      expect(html, contains('動態定價個人畫像稽核報告'));
      expect(html, contains(report.fingerprint.sha256Hash));
      expect(html, contains('bar-fill'));
      expect(html, contains('Criteo'));
      expect(html, contains('Shopee 蝦皮購物'));
      // Verify zero external scripts/stylesheets/CDNs
      expect(html, isNot(contains('http://')));
      expect(html, isNot(contains('https://')));
      // Verify XSS payload is strictly HTML-escaped
      expect(html, isNot(contains('<script>alert("xss")</script>')));
      expect(
        html,
        contains('&lt;script&gt;alert(&quot;xss&quot;)&lt;/script&gt;'),
      );
      expect(html, contains('&#39;quote&#39;'));
    });
  });
}
