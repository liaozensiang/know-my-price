import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/db/local_database.dart';
import 'core/demo/demo_data_factory.dart';
import 'core/parsers/cloud_export_parser.dart';
import 'core/parsers/ios_privacy_report_parser.dart';
import 'core/platform/native_bridge.dart';
import 'core/report/report_exporter.dart';
import 'core/scoring/device_fingerprint_service.dart';
import 'core/scoring/pricing_scoring_engine.dart';
import 'core/tracker/tracker_matcher.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const fingerprintService = Sha256DeviceFingerprintService();
  const iosParser = DefaultIosPrivacyReportParser();

  final controller = AppController(
    nativeBridge: MethodChannelNativeBridge(),
    trackerMatcher: CompactTrackerMatcher(),
    localDb: SqfliteLocalDatabase(),
    iosReportParser: iosParser,
    cloudExportParser: const DefaultCloudExportParser(iosParser: iosParser),
    fingerprintService: fingerprintService,
    pricingScoringEngine: const ExplainablePricingScoringEngine(
      fingerprintService: fingerprintService,
    ),
    reportExporter: const DefaultReportExporter(),
    demoBridge: MockNativeBridge(),
    demoTrackerBuilder: DemoDataFactory.createDemoTrackerAudit,
    demoCloudBuilder: DemoDataFactory.createDemoCloudProfile,
  );

  // Kick off passive zero-permission scan, local DB init, and VPN status sync.
  controller.initialize();

  runApp(KnowMyPriceApp(controller: controller));
}
