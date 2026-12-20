import '../models/models.dart';

/// Factory for realistic, rich offline demonstration data covering Module B
/// (network tracker audit) and Module C (Meta & Google Takeout cloud exports).
class DemoDataFactory {
  const DemoDataFactory._();

  static TrackerAuditResult createDemoTrackerAudit({int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    const googleTracker = TrackerEntityInfo(
      matchedDomain: 'googleads.g.doubleclick.net',
      entity: 'Google LLC',
      categories: ['Advertising', 'Analytics', 'Ad Motivated Tracking'],
      fingerprintingScore: 2,
      prevalence: 0.85,
      pricingRelevance: '跨站廣告競價與高轉換意圖受眾分群的核心基礎設施',
    );
    const metaTracker = TrackerEntityInfo(
      matchedDomain: 'graph.facebook.com',
      entity: 'Meta Platforms',
      categories: ['Advertising', 'Social - Share', 'Audience Measurement'],
      fingerprintingScore: 2,
      prevalence: 0.72,
      pricingRelevance: '整合 App 內購買與站外 Pixel 事件，建構高消費力商業受眾',
    );
    const appsFlyerTracker = TrackerEntityInfo(
      matchedDomain: 'launches.appsflyer.com',
      entity: 'AppsFlyer',
      categories: ['Attribution', 'Analytics', 'Advertising'],
      fingerprintingScore: 3,
      prevalence: 0.44,
      pricingRelevance: '跨 App 歸因與終身價值（LTV）模型，常被電商與旅遊 App 用於分層定價',
    );
    const criteoTracker = TrackerEntityInfo(
      matchedDomain: 'bidder.criteo.com',
      entity: 'Criteo',
      categories: ['Advertising', 'Retargeting', 'Personalization'],
      fingerprintingScore: 2,
      prevalence: 0.39,
      pricingRelevance: '專門追蹤商品比價與購物車放棄紀錄，觸發動態再行銷報價',
    );
    const appierTracker = TrackerEntityInfo(
      matchedDomain: 'tr.appier.net',
      entity: 'Appier',
      categories: ['Advertising', 'Personalization', 'AI Prediction'],
      fingerprintingScore: 2,
      prevalence: 0.28,
      pricingRelevance: '以 AI 預測購買猶豫度與願付價格，廣泛部署於亞洲電商與訂房平台',
    );
    const lineTagTracker = TrackerEntityInfo(
      matchedDomain: 'tr.line.me',
      entity: 'LINE Tag (LY Corp)',
      categories: ['Advertising', 'Retargeting', 'Analytics'],
      fingerprintingScore: 1,
      prevalence: 0.35,
      pricingRelevance: '串聯台灣主流電商與 LINE 官方帳號會員標籤，進行精準推播與差異化優惠',
    );
    const fpjsTracker = TrackerEntityInfo(
      matchedDomain: 'api.fpjs.io',
      entity: 'FingerprintJS',
      categories: ['Fingerprinting', 'Fraud Prevention'],
      fingerprintingScore: 3,
      prevalence: 0.14,
      pricingRelevance: '無 Cookie 高精度瀏覽器／裝置指紋識別，即使開啟無痕視窗仍可辨識回訪客',
    );
    const brazeTracker = TrackerEntityInfo(
      matchedDomain: 'sdk.iad-01.braze.com',
      entity: 'Braze',
      categories: ['CRM', 'Personalization', 'Analytics'],
      fingerprintingScore: 1,
      prevalence: 0.24,
      pricingRelevance: '即時行為觸發式行銷與分眾折扣引擎，依活躍度調整優惠券發放門檻',
    );

    final topEntities = <EntityHitSummary>[
      const EntityHitSummary(
        entity: 'Google LLC',
        totalHits: 34,
        uniqueDomains: 4,
        categories: ['Advertising', 'Analytics', 'Ad Motivated Tracking'],
        maxFingerprintingScore: 2,
        pricingRelevance: '跨站廣告競價與高轉換意圖受眾分群的核心基礎設施',
        associatedApps: [
          'com.shopee.tw',
          'com.agoda.mobile.consumer',
          'com.ubercab',
          'com.momo.shop',
        ],
      ),
      const EntityHitSummary(
        entity: 'Meta Platforms',
        totalHits: 27,
        uniqueDomains: 3,
        categories: ['Advertising', 'Audience Measurement', 'Retargeting'],
        maxFingerprintingScore: 2,
        pricingRelevance: '整合 App 內購買與站外 Pixel 事件，建構高消費力商業受眾',
        associatedApps: [
          'com.shopee.tw',
          'com.momo.shop',
          'com.foodpanda.android',
        ],
      ),
      const EntityHitSummary(
        entity: 'AppsFlyer',
        totalHits: 19,
        uniqueDomains: 3,
        categories: ['Attribution', 'Analytics', 'Advertising'],
        maxFingerprintingScore: 3,
        pricingRelevance: '跨 App 歸因與終身價值（LTV）模型，常被電商與旅遊 App 用於分層定價',
        associatedApps: [
          'com.agoda.mobile.consumer',
          'com.ubercab',
          'com.foodpanda.android',
        ],
      ),
      const EntityHitSummary(
        entity: 'Criteo',
        totalHits: 15,
        uniqueDomains: 2,
        categories: ['Advertising', 'Retargeting', 'Personalization'],
        maxFingerprintingScore: 2,
        pricingRelevance: '專門追蹤商品比價與購物車放棄紀錄，觸發動態再行銷報價',
        associatedApps: ['com.agoda.mobile.consumer', 'com.momo.shop'],
      ),
      const EntityHitSummary(
        entity: 'Appier',
        totalHits: 11,
        uniqueDomains: 2,
        categories: ['Advertising', 'Personalization', 'AI Prediction'],
        maxFingerprintingScore: 2,
        pricingRelevance: '以 AI 預測購買猶豫度與願付價格，廣泛部署於亞洲電商與訂房平台',
        associatedApps: ['com.momo.shop', 'com.shopee.tw'],
      ),
      const EntityHitSummary(
        entity: 'LINE Tag (LY Corp)',
        totalHits: 10,
        uniqueDomains: 2,
        categories: ['Advertising', 'Retargeting', 'Analytics'],
        maxFingerprintingScore: 1,
        pricingRelevance: '串聯台灣主流電商與 LINE 官方帳號會員標籤，進行精準推播與差異化優惠',
        associatedApps: ['com.momo.shop', 'com.shopee.tw'],
      ),
      const EntityHitSummary(
        entity: 'Braze',
        totalHits: 8,
        uniqueDomains: 1,
        categories: ['CRM', 'Personalization', 'Analytics'],
        maxFingerprintingScore: 1,
        pricingRelevance: '即時行為觸發式行銷與分眾折扣引擎，依活躍度調整優惠券發放門檻',
        associatedApps: ['com.ubercab', 'com.foodpanda.android'],
      ),
      const EntityHitSummary(
        entity: 'FingerprintJS',
        totalHits: 5,
        uniqueDomains: 1,
        categories: ['Fingerprinting', 'Fraud Prevention'],
        maxFingerprintingScore: 3,
        pricingRelevance: '無 Cookie 高精度瀏覽器／裝置指紋識別，即使開啟無痕視窗仍可辨識回訪客',
        associatedApps: ['com.agoda.mobile.consumer'],
      ),
    ];

    final appBreakdowns = <AppTrackerBreakdown>[
      const AppTrackerBreakdown(
        appIdentifier: 'com.agoda.mobile.consumer',
        totalNetworkHits: 52,
        trackerHits: 36,
        trackerEntities: [
          'Google LLC',
          'AppsFlyer',
          'Criteo',
          'FingerprintJS',
        ],
        sensorAccessCounts: {'location': 14},
      ),
      const AppTrackerBreakdown(
        appIdentifier: 'com.shopee.tw',
        totalNetworkHits: 48,
        trackerHits: 31,
        trackerEntities: [
          'Google LLC',
          'Meta Platforms',
          'Appier',
          'LINE Tag (LY Corp)',
        ],
        sensorAccessCounts: {'location': 6, 'photos': 2},
      ),
      const AppTrackerBreakdown(
        appIdentifier: 'com.ubercab',
        totalNetworkHits: 41,
        trackerHits: 24,
        trackerEntities: ['Google LLC', 'AppsFlyer', 'Braze'],
        sensorAccessCounts: {'location': 28},
      ),
      const AppTrackerBreakdown(
        appIdentifier: 'com.momo.shop',
        totalNetworkHits: 37,
        trackerHits: 23,
        trackerEntities: [
          'Google LLC',
          'Meta Platforms',
          'Criteo',
          'Appier',
          'LINE Tag (LY Corp)',
        ],
        sensorAccessCounts: {'location': 3},
      ),
      const AppTrackerBreakdown(
        appIdentifier: 'com.foodpanda.android',
        totalNetworkHits: 32,
        trackerHits: 15,
        trackerEntities: ['Meta Platforms', 'AppsFlyer', 'Braze'],
        sensorAccessCounts: {'location': 19},
      ),
    ];

    final recentDnsEvents = <DnsQueryEvent>[
      DnsQueryEvent(
        id: 1,
        domain: 'bidder.criteo.com',
        queryType: 'A',
        timestampMs: now - 15 * 1000,
        foregroundAppHint: 'com.agoda.mobile.consumer',
        trackerInfo: criteoTracker,
      ),
      DnsQueryEvent(
        id: 2,
        domain: 'api.fpjs.io',
        queryType: 'HTTPS',
        timestampMs: now - 35 * 1000,
        foregroundAppHint: 'com.agoda.mobile.consumer',
        trackerInfo: fpjsTracker,
      ),
      DnsQueryEvent(
        id: 3,
        domain: 'launches.appsflyer.com',
        queryType: 'A',
        timestampMs: now - 60 * 1000,
        foregroundAppHint: 'com.ubercab',
        trackerInfo: appsFlyerTracker,
      ),
      DnsQueryEvent(
        id: 4,
        domain: 'googleads.g.doubleclick.net',
        queryType: 'AAAA',
        timestampMs: now - 95 * 1000,
        foregroundAppHint: 'com.shopee.tw',
        trackerInfo: googleTracker,
      ),
      DnsQueryEvent(
        id: 5,
        domain: 'graph.facebook.com',
        queryType: 'A',
        timestampMs: now - 130 * 1000,
        foregroundAppHint: 'com.momo.shop',
        trackerInfo: metaTracker,
      ),
      DnsQueryEvent(
        id: 6,
        domain: 'tr.appier.net',
        queryType: 'A',
        timestampMs: now - 170 * 1000,
        foregroundAppHint: 'com.momo.shop',
        trackerInfo: appierTracker,
      ),
      DnsQueryEvent(
        id: 7,
        domain: 'tr.line.me',
        queryType: 'A',
        timestampMs: now - 210 * 1000,
        foregroundAppHint: 'com.shopee.tw',
        trackerInfo: lineTagTracker,
      ),
      DnsQueryEvent(
        id: 8,
        domain: 'sdk.iad-01.braze.com',
        queryType: 'A',
        timestampMs: now - 250 * 1000,
        foregroundAppHint: 'com.foodpanda.android',
        trackerInfo: brazeTracker,
      ),
      DnsQueryEvent(
        id: 9,
        domain: 'api.cwa.gov.tw',
        queryType: 'A',
        timestampMs: now - 300 * 1000,
        foregroundAppHint: 'tw.gov.cwa.weather',
      ),
      DnsQueryEvent(
        id: 10,
        domain: 'time.apple.com',
        queryType: 'A',
        timestampMs: now - 360 * 1000,
        foregroundAppHint: 'system',
      ),
    ];

    return TrackerAuditResult(
      sourceLabel: 'Demo 模擬網路追蹤稽核',
      totalEvents: 210,
      trackerEvents: 129,
      uniqueTrackerDomains: 18,
      topEntities: topEntities,
      appBreakdowns: appBreakdowns,
      recentDnsEvents: recentDnsEvents,
      generatedAtMs: now,
    );
  }

  static CloudProfileResult createDemoCloudProfile({int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    const dayMs = 24 * 60 * 60 * 1000;

    final offMetaCompanies = <OffMetaCompanyEvent>[
      OffMetaCompanyEvent(
        companyName: 'Shopee 蝦皮購物',
        eventCount: 68,
        eventTypes: const ['VIEW_CONTENT', 'ADD_TO_CART', 'PURCHASE', 'SEARCH'],
        lastEventTimestampMs: now - 2 * 60 * 60 * 1000,
      ),
      OffMetaCompanyEvent(
        companyName: 'Agoda 訂房網',
        eventCount: 44,
        eventTypes: const ['SEARCH', 'VIEW_CONTENT', 'INITIATE_CHECKOUT'],
        lastEventTimestampMs: now - 5 * 60 * 60 * 1000,
      ),
      OffMetaCompanyEvent(
        companyName: 'Uber / Uber Eats',
        eventCount: 39,
        eventTypes: const ['APP_LAUNCH', 'PURCHASE', 'CUSTOM'],
        lastEventTimestampMs: now - 1 * dayMs,
      ),
      OffMetaCompanyEvent(
        companyName: 'momo 購物網',
        eventCount: 35,
        eventTypes: const ['VIEW_CONTENT', 'ADD_TO_CART', 'PURCHASE'],
        lastEventTimestampMs: now - 2 * dayMs,
      ),
      OffMetaCompanyEvent(
        companyName: 'Starbucks 星巴克',
        eventCount: 21,
        eventTypes: const ['APP_LAUNCH', 'PURCHASE'],
        lastEventTimestampMs: now - 3 * dayMs,
      ),
      OffMetaCompanyEvent(
        companyName: 'Klook 客路旅遊',
        eventCount: 18,
        eventTypes: const ['SEARCH', 'VIEW_CONTENT', 'ADD_TO_CART'],
        lastEventTimestampMs: now - 4 * dayMs,
      ),
      OffMetaCompanyEvent(
        companyName: '長榮航空 EVA Air',
        eventCount: 12,
        eventTypes: const ['SEARCH', 'VIEW_CONTENT'],
        lastEventTimestampMs: now - 6 * dayMs,
      ),
    ];

    final totalOffMetaEvents = offMetaCompanies.fold<int>(
      0,
      (sum, item) => sum + item.eventCount,
    );

    final metaSummary = MetaExportSummary(
      adInterests: const [
        '商務艙與航空哩程',
        '五星級精品飯店',
        '日本東京自由行',
        '精品腕錶與名牌配件',
        '股票投資與 ETF 理財',
        '高回饋旅遊信用卡',
        '米其林餐飲與精緻美食',
        '高爾夫球與休閒運動',
        'Apple 旗艦生態系',
        '豪華電動車與休旅車',
        '即時外送與便利零售',
        '精品咖啡與手沖器具',
        '房地產與都會住宅',
        '線上串流影音訂閱',
        '居家智慧家電',
      ],
      offMetaCompanies: offMetaCompanies,
      customAudienceAdvertisers: const [
        'Shopee Taiwan',
        'Agoda Company Pte. Ltd.',
        'Uber Technologies Inc.',
        'momo 富邦媒體科技',
        'Starbucks Taiwan',
        '長榮航空 EVA Air',
        '國泰世華銀行',
        'Klook Travel',
        'Booking.com',
        '誠品線上 eslite',
      ],
      totalOffMetaEvents: totalOffMetaEvents,
      parsedFiles: const [
        'ads_interests.json',
        'your_off-facebook_activity.json',
        'advertisers_using_your_activity_or_information.json',
      ],
      parsedAtMs: now,
    );

    final googleSummary = GoogleTakeoutSummary(
      totalActivityRecords: 486,
      topSearchKeywords: const {
        '東京 商務艙 機票': 14,
        '京都 五星級 溫泉飯店': 11,
        '桃園機場 專車接送': 9,
        'iPhone 16 Pro Max 512GB': 8,
        '高回饋 旅遊信用卡': 7,
        '信義區 米其林 餐廳': 6,
        'Uber 乘車 優惠': 5,
        '高股息 ETF 配息': 5,
      },
      shoppingAndTravelSignals: const [
        '東京羽田商務艙機票比價',
        'Agoda 京都嵐山五星溫泉飯店',
        '桃園機場專車接送預約',
        'iPhone 16 Pro Max 512GB 購機方案',
        'RIMOWA 登機箱價格查詢',
        '信義區米其林餐廳訂位',
      ],
      activeHourHistogram: const {
        0: 14,
        1: 6,
        7: 18,
        8: 42,
        9: 36,
        12: 39,
        13: 27,
        17: 31,
        18: 52,
        19: 48,
        21: 45,
        22: 58,
        23: 37,
      },
      locationPointCount: 1840,
      estimatedUniquePlaces: 34,
      parsedFiles: const ['MyActivity.json', 'Records.json'],
      parsedAtMs: now,
    );

    return CloudProfileResult(
      metaSummary: metaSummary,
      googleSummary: googleSummary,
    );
  }
}
