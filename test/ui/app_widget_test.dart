import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:know_my_price/app.dart';
import 'package:know_my_price/core/contracts/service_contracts.dart';
import 'package:know_my_price/core/models/models.dart';
import 'package:know_my_price/core/platform/native_bridge.dart';
import 'package:know_my_price/state/app_controller.dart';

class _FakeTrackerMatcher implements TrackerMatcherService {
  bool _loaded = false;

  @override
  Future<void> ensureLoaded() async {
    _loaded = true;
  }

  @override
  bool get isLoaded => _loaded;

  @override
  int get domainCount => 128;

  @override
  TrackerEntityInfo? matchDomain(String hostname) {
    if (hostname.contains('facebook') || hostname.contains('criteo')) {
      return TrackerEntityInfo(
        matchedDomain: hostname,
        entity: hostname.contains('facebook') ? 'Meta Platforms' : 'Criteo',
        categories: const ['Advertising', 'Retargeting'],
        fingerprintingScore: 3,
        prevalence: 0.4,
        pricingRelevance: '跨 App 行為歸因與受眾再行銷。',
      );
    }
    return null;
  }

  @override
  TrackerAuditResult summarizeDnsEvents(List<DnsQueryEvent> events) {
    final trackers = events.where((e) => e.isTracker).toList();
    return TrackerAuditResult(
      sourceLabel: 'Android DNS Monitor',
      totalEvents: events.length,
      trackerEvents: trackers.length,
      uniqueTrackerDomains: trackers.map((e) => e.domain).toSet().length,
      topEntities: trackers.isEmpty
          ? const []
          : [
              EntityHitSummary(
                entity: trackers.first.trackerInfo!.entity,
                totalHits: trackers.length,
                uniqueDomains: 1,
                categories: trackers.first.trackerInfo!.categories,
                maxFingerprintingScore: 3,
                pricingRelevance: trackers.first.trackerInfo!.pricingRelevance,
              ),
            ],
      recentDnsEvents: events,
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  TrackerAuditResult summarizeIosReport({
    required List<IosNetworkActivityEvent> networkEvents,
    required List<IosPrivacyAccessEvent> accessEvents,
  }) {
    return TrackerAuditResult.empty('iOS App Privacy Report');
  }
}

class _FakeLocalDb implements LocalDatabaseService {
  final List<DnsQueryEvent> _events = [];

  @override
  Future<void> init() async {}

  @override
  Future<void> insertDnsEvent(DnsQueryEvent event) async {
    _events.insert(0, event);
  }

  @override
  Future<void> insertDnsEvents(List<DnsQueryEvent> events) async {
    _events.insertAll(0, events);
  }

  @override
  Future<List<DnsQueryEvent>> getRecentDnsEvents({int limit = 500}) async {
    return _events.take(limit).toList();
  }

  @override
  Future<int> getDnsEventCount() async => _events.length;

  @override
  Future<void> clearDnsEvents() async => _events.clear();

  @override
  Future<void> close() async {}
}

class _FakeIosParser implements IosPrivacyReportParser {
  @override
  Future<TrackerAuditResult> parseNdjsonFile(
    String filePath,
    TrackerMatcherService matcher,
  ) async => TrackerAuditResult.empty('iOS App Privacy Report');

  @override
  TrackerAuditResult parseNdjsonString(
    String ndjsonContent,
    TrackerMatcherService matcher,
  ) => TrackerAuditResult.empty('iOS App Privacy Report');
}

class _FakeCloudParser implements CloudExportParser {
  @override
  Future<AutoParsedCloudFile> parseFileFromPath(
    String filePath,
    TrackerMatcherService matcher,
  ) async {
    return const AutoParsedCloudFile(
      detectedType: 'unknown',
      message: '無法辨識測試檔案',
    );
  }

  @override
  GoogleTakeoutSummary parseGoogleJsonMap(
    Map<String, String> fileNameToContent,
  ) {
    return GoogleTakeoutSummary(
      totalActivityRecords: 0,
      topSearchKeywords: const {},
      shoppingAndTravelSignals: const [],
      activeHourHistogram: const {},
      locationPointCount: 0,
      estimatedUniquePlaces: 0,
      parsedFiles: const [],
      parsedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  MetaExportSummary parseMetaJsonMap(Map<String, String> fileNameToContent) {
    return MetaExportSummary(
      adInterests: const [],
      offMetaCompanies: const [],
      customAudienceAdvertisers: const [],
      totalOffMetaEvents: 0,
      parsedFiles: const [],
      parsedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class _FakeFingerprintService implements DeviceFingerprintService {
  @override
  DeviceFingerprintResult compute(PassiveDeviceSignals passive) {
    return DeviceFingerprintResult(
      sha256Hash:
          '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
      estimatedEntropyBits: 18.4,
      uniquenessTier: '高獨特性',
      contributingSignals: {
        'model': passive.model,
        'screen': '${passive.screenWidthPx}x${passive.screenHeightPx}',
        'timezone': passive.timezone,
      },
    );
  }
}

class _FakeScoringEngine implements PricingScoringEngine {
  @override
  DynamicPricingReport evaluate({
    required DeviceSnapshot device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
    bool isDemoData = false,
  }) {
    final affluenceScore = isDemoData ? 82 : 48;
    final urgencyScore = isDemoData ? 76 : 32;
    final exposureScore = (trackerAudit != null && trackerAudit.trackerEvents > 0)
        ? 85
        : 28;
    final overall = ((affluenceScore + urgencyScore + exposureScore) / 3)
        .round();

    return DynamicPricingReport(
      overallRiskScore: overall,
      personaHeadline: isDemoData
          ? '高消費力・高急迫性商旅目標客群'
          : '一般本機裝置輪廓（部分資料待補充）',
      personaNarrative: isDemoData
          ? '系統綜合旗艦硬體、低電量乘車情境、跨 App 追蹤器與 Meta/Google 檔案，判定為高動態定價敏感度對象。'
          : '目前僅依據本機零權限裝置訊號評估，建議開啟追蹤監控或匯入巨頭檔案以還原完整畫像。',
      fingerprint: _FakeFingerprintService().compute(device.passive),
      affluence: PricingDimensionScore(
        id: 'affluence',
        title: '消費力推論',
        score: affluenceScore,
        levelLabel: affluenceScore >= 70 ? '高消費力' : '中等消費力',
        summary: '依據旗艦機型、螢幕規格與消費興趣標籤推估支付意願。',
        evidences: [
          EvidenceItem(
            signalName: '旗艦硬體機型',
            observedValue: '${device.passive.manufacturer} ${device.passive.model}',
            impactPoints: isDemoData ? 18 : 6,
            pricingInterpretation: '高單價旗艦機常被旅宿與叫車演算法歸類為低價格彈性客群。',
            sourceModule: 'A',
          ),
        ],
      ),
      urgency: PricingDimensionScore(
        id: 'urgency',
        title: '當下急迫性',
        score: urgencyScore,
        levelLabel: urgencyScore >= 70 ? '高度急迫' : '平穩情境',
        summary: '結合電量、行動網路、移動狀態與深夜活躍作息判斷比價耐心。',
        evidences: [
          EvidenceItem(
            signalName: '低電量未充電狀態',
            observedValue: '${device.passive.batteryLevel}% (${device.passive.motionState.labelZh})',
            impactPoints: isDemoData ? 16 : -4,
            pricingInterpretation: '低電量且處於移動中時，使用者較難從容跨平台比價。',
            sourceModule: 'A',
          ),
        ],
      ),
      exposure: PricingDimensionScore(
        id: 'exposure',
        title: '跨平台追蹤暴露度',
        score: exposureScore,
        levelLabel: exposureScore >= 70 ? '高度暴露' : '低度暴露',
        summary: '評估廣告歸因 SDK、外部回傳商家與第三方追蹤網域密集度。',
        evidences: [
          EvidenceItem(
            signalName: '追蹤器連線密度',
            observedValue: trackerAudit != null
                ? '${trackerAudit.trackerEvents}/${trackerAudit.totalEvents} 筆追蹤連線'
                : '尚無監控紀錄',
            impactPoints: isDemoData ? 20 : 0,
            pricingInterpretation: '跨 App 廣告歸因會讓商家得知你剛在其他平台搜尋過相同商品。',
            sourceModule: 'B',
          ),
          if (cloudProfile != null && cloudProfile.hasAnyData)
            const EvidenceItem(
              signalName: '站外商家回傳紀錄',
              observedValue: 'Meta Off-Activity 102 筆回傳',
              impactPoints: 15,
              pricingInterpretation: '電商與訂房網站已將你的瀏覽與結帳放棄紀錄回傳至廣告平台。',
              sourceModule: 'C',
            ),
        ],
      ),
      actionableTips: const [
        '下單機票與訂房前，改用無痕視窗並避免在電量低於 20% 時急迫結帳。',
        '關閉 App 跨站追蹤權限，並定期清除 Meta「站外動態」連結紀錄。',
        '同筆高價訂單可於 Wi-Fi 與不同裝置交叉比價，避免單一指紋被鎖定。',
      ],
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
      isDemoData: isDemoData,
    );
  }
}

class _FakeReportExporter implements ReportExporter {
  @override
  String toHtml(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  }) => '<html><body><h1>${report.personaHeadline}</h1></body></html>';

  @override
  String toMarkdown(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  }) => '# Know My Price 報告\n\n風險分數：${report.overallRiskScore}\n';
}

class _PrivateDnsMockBridge extends MockNativeBridge {
  _PrivateDnsMockBridge() : super(simulateAndroid: true);

  @override
  Future<DnsVpnStatus> getDnsVpnStatus() async => const DnsVpnStatus(
    supported: true,
    isRunning: false,
    totalQueriesCaptured: 0,
    privateDnsMode: 'strict',
  );
}

AppController _buildController({NativeBridge? liveBridge}) {
  return AppController(
    nativeBridge: liveBridge ?? MockNativeBridge(simulateAndroid: true),
    trackerMatcher: _FakeTrackerMatcher(),
    localDb: _FakeLocalDb(),
    iosReportParser: _FakeIosParser(),
    cloudExportParser: _FakeCloudParser(),
    fingerprintService: _FakeFingerprintService(),
    pricingScoringEngine: _FakeScoringEngine(),
    reportExporter: _FakeReportExporter(),
  );
}

void main() {
  testWidgets(
    'KnowMyPriceApp navigates all 5 tabs and toggles Demo Mode without overflow on 360px screen',
    (WidgetTester tester) async {
      // Narrow 360px phone viewport to catch any RenderFlex overflow
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _buildController();
      addTearDown(controller.dispose);

      await controller.initialize();

      await tester.pumpWidget(KnowMyPriceApp(controller: controller));
      await tester.pumpAndSettle();

      // Tab 0: Dashboard
      expect(find.text('100% 本機離線運算'), findsOneWidget);
      expect(find.text('示範模式：關閉'), findsOneWidget);
      expect(find.text('三大動態定價剖析維度'), findsOneWidget);
      expect(find.text('消費力推論'), findsOneWidget);

      // Toggle Demo Mode ON
      await tester.tap(find.byKey(const Key('demo_mode_chip')));
      await tester.pumpAndSettle();

      expect(controller.isDemoMode, isTrue);
      expect(find.text('示範模式：開啟'), findsOneWidget);
      expect(find.text('高消費力・高急迫性商旅目標客群'), findsOneWidget);

      // Tab 1: Device Lab (模組 A)
      await tester.tap(find.text('訊號'));
      await tester.pumpAndSettle();
      expect(find.text('SHA-256 裝置指紋'), findsOneWidget);
      expect(find.text('Level 0｜零權限暴露區'), findsOneWidget);

      // Scroll down to verify Level 1 renders cleanly
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('Level 1｜授權進階區'), findsOneWidget);

      // Tab 2: Tracker Monitor (模組 B)
      await tester.tap(find.text('追蹤'));
      await tester.pumpAndSettle();
      expect(find.text('Android 本機 DNS-only VPN 監控'), findsOneWidget);
      expect(find.text('iOS App 隱私權報告 (.ndjson)'), findsOneWidget);
      expect(find.text('跨 App 追蹤器分析總覽'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Top 追蹤母公司排行'), findsOneWidget);

      // Tab 3: Cloud Exports (模組 C)
      await tester.tap(find.text('巨頭'));
      await tester.pumpAndSettle();
      expect(find.text('100% 本機離線解析承諾'), findsOneWidget);
      expect(
        find.text('匯入 Meta JSON / Google Takeout / ZIP'),
        findsOneWidget,
      );
      expect(find.text('Meta (FB / IG) 演算法檔案解析'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -750));
      await tester.pumpAndSettle();
      expect(find.text('Google Takeout 行為作息解析'), findsOneWidget);

      // Tab 4: Pricing Report (模組 D)
      await tester.tap(find.text('報告'));
      await tester.pumpAndSettle();
      expect(find.text('可解釋證據鏈（Evidence Chain）'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('反動態定價實戰建議'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('反動態定價實戰建議'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('本機預覽 Markdown 報告全文'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('匯出 HTML 報告'), findsOneWidget);
      expect(find.text('匯出 Markdown 報告'), findsOneWidget);

      // Open Markdown preview modal
      await tester.tap(find.text('本機預覽 Markdown 報告全文'));
      await tester.pumpAndSettle();
      expect(find.text('Markdown 報告預覽'), findsOneWidget);

      // Close preview modal
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Return to Dashboard and toggle Demo Mode OFF
      await tester.tap(find.text('總覽'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('demo_mode_chip')));
      await tester.pumpAndSettle();

      expect(controller.isDemoMode, isFalse);
      expect(find.text('示範模式：關閉'), findsOneWidget);
    },
  );

  testWidgets('Shows Private DNS warning card when strict Private DNS is detected', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _buildController(liveBridge: _PrivateDnsMockBridge());
    addTearDown(controller.dispose);

    await controller.initialize();

    await tester.pumpWidget(KnowMyPriceApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('追蹤'));
    await tester.pumpAndSettle();

    expect(find.textContaining('私人 DNS'), findsWidgets);
    expect(find.text('前往網路設定'), findsOneWidget);
  });
}
