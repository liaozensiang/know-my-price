import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:know_my_price/app.dart';
import 'package:know_my_price/core/db/local_database.dart';
import 'package:know_my_price/core/demo/demo_data_factory.dart';
import 'package:know_my_price/core/parsers/cloud_export_parser.dart';
import 'package:know_my_price/core/parsers/ios_privacy_report_parser.dart';
import 'package:know_my_price/core/platform/native_bridge.dart';
import 'package:know_my_price/core/report/report_exporter.dart';
import 'package:know_my_price/core/scoring/device_fingerprint_service.dart';
import 'package:know_my_price/core/scoring/pricing_scoring_engine.dart';
import 'package:know_my_price/core/tracker/tracker_matcher.dart';
import 'package:know_my_price/state/app_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  testWidgets(
    'Full end-to-end integration: concrete services wire cleanly into KnowMyPriceApp',
    (WidgetTester tester) async {
      final radarJson = File(
        'assets/tracker_radar_compact.json',
      ).readAsStringSync();
      final trackerMatcher = CompactTrackerMatcher.fromJsonString(radarJson);
      final localDb = SqfliteLocalDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      const fingerprintService = Sha256DeviceFingerprintService();
      const iosParser = DefaultIosPrivacyReportParser();
      const cloudParser = DefaultCloudExportParser(iosParser: iosParser);
      const scoringEngine = ExplainablePricingScoringEngine(
        fingerprintService: fingerprintService,
      );
      const exporter = DefaultReportExporter();

      final controller = AppController(
        nativeBridge: MockNativeBridge(simulateAndroid: true),
        trackerMatcher: trackerMatcher,
        localDb: localDb,
        iosReportParser: iosParser,
        cloudExportParser: cloudParser,
        fingerprintService: fingerprintService,
        pricingScoringEngine: scoringEngine,
        reportExporter: exporter,
        demoBridge: MockNativeBridge(simulateAndroid: true),
        demoTrackerBuilder: DemoDataFactory.createDemoTrackerAudit,
        demoCloudBuilder: DemoDataFactory.createDemoCloudProfile,
        initialDemoMode: true,
      );

      addTearDown(() async {
        controller.dispose();
        await tester.runAsync(() => localDb.close());
      });

      await tester.runAsync(() => controller.initialize());

      await tester.pumpWidget(KnowMyPriceApp(controller: controller));
      await tester.pumpAndSettle();

      // Verify concrete scoring engine generated a real dynamic pricing report.
      expect(controller.pricingReport, isNotNull);
      expect(controller.pricingReport!.overallRiskScore, greaterThan(50));
      expect(find.text('總覽'), findsOneWidget);
      expect(find.text('訊號'), findsOneWidget);
      expect(find.text('追蹤'), findsOneWidget);
      expect(find.text('巨頭'), findsOneWidget);
      expect(find.text('報告'), findsOneWidget);

      // Navigate across all 5 tabs and verify zero exceptions.
      for (final label in ['訊號', '追蹤', '巨頭', '報告', '總覽']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      // Verify Markdown and HTML exports succeed end-to-end.
      final md = controller.generateReportPreview(asHtml: false);
      expect(md, isNotNull);
      expect(md, contains('Know My Price'));
      final html = controller.generateReportPreview(asHtml: true);
      expect(html, isNotNull);
      expect(html, contains('<!DOCTYPE html>'));
    },
  );
}
