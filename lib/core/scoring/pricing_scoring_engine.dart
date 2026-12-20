import 'dart:math' as math;

import '../contracts/service_contracts.dart';
import '../models/models.dart';
import 'device_fingerprint_service.dart';

/// Transparent, rule-based dynamic pricing profiling engine.
/// Evaluates affluence, situational urgency, and cross-platform tracking exposure
/// using whatever data layers (Module A, B, C) are currently available.
class ExplainablePricingScoringEngine implements PricingScoringEngine {
  const ExplainablePricingScoringEngine({
    DeviceFingerprintService? fingerprintService,
  }) : _fingerprintService =
           fingerprintService ?? const Sha256DeviceFingerprintService();

  final DeviceFingerprintService _fingerprintService;

  static const List<String> _ultraFlagshipKeywords = [
    'pro max',
    'ultra',
    'fold',
    'sm-s938',
    'sm-s928',
    'sm-s918',
    'sm-f9',
    'rog phone',
    'iphone17,2',
    'iphone16,2',
    'iphone15,3',
  ];

  static const List<String> _flagshipKeywords = [
    'iphone17,1',
    'iphone16,1',
    'iphone15,2',
    'iphone 16',
    'iphone 15',
    'iphone 14 pro',
    'pixel 9 pro',
    'pixel 8 pro',
    'pixel 9',
    'pixel 8',
    'galaxy s25',
    'galaxy s24',
    'galaxy s23',
    'sm-s9',
    'flip',
    'sm-f7',
    'xiaomi 15',
    'xiaomi 14',
    'find x',
    'x100 pro',
    'x200 pro',
    'mate 60',
    'mate 70',
    'ipad pro',
  ];

  static const List<String> _budgetKeywords = [
    'redmi',
    'poco',
    'moto g',
    'moto e',
    'galaxy a0',
    'galaxy a1',
    'galaxy a2',
    'sm-a0',
    'sm-a1',
    'sm-a2',
    'realme c',
    'oppo a',
    'vivo y',
    'nokia',
    'tecno',
    'infinix',
    'itel',
    'iphone se',
    'budget',
    'lite',
    ' go',
  ];

  static const List<String> _affluentInterestKeywords = [
    'luxury',
    'first class',
    'business class',
    'fine dining',
    'golf',
    'yacht',
    'watch',
    'rolex',
    'louis vuitton',
    'hermes',
    'chanel',
    'investment',
    'wealth',
    'stock',
    'real estate',
    'private banking',
    'frequent flyer',
    'boutique hotel',
    'five-star',
    'resort',
    'airline',
    'tesla',
    'porsche',
    'bmw',
    'mercedes',
    '精品',
    '頭等艙',
    '商務艙',
    '高爾夫',
    '投資',
    '理財',
    '股票',
    '房地產',
    '五星級',
    '頂級',
    '米其林',
    '航空',
    '飯店',
    '名錶',
    '奢華',
    '財富管理',
    '信用卡',
    '自由行',
    '豪華',
  ];

  static const List<String> _urgentAppKeywords = [
    'uber',
    'ubereats',
    'foodpanda',
    'grab',
    'lyft',
    'bolt',
    'yoxi',
    '55688',
    'taxi',
    'agoda',
    'booking',
    'airbnb',
    'klook',
    'kkday',
    'expedia',
    'trip.com',
    'skyscanner',
    'doordash',
    'deliveroo',
    'thsr',
    '高鐵',
    '台鐵',
    '外送',
    '叫車',
    '訂房',
    '航空',
  ];

  static const List<String> _highRiskTrackerEntities = [
    'criteo',
    'appsflyer',
    'liveramp',
    'meta',
    'facebook',
    'google',
    'appier',
    'fingerprintjs',
    'fingerprint',
    'kochava',
    'adjust',
    'branch',
    'braze',
    'taboola',
    'outbrain',
    'bytedance',
    'tiktok',
    'line',
  ];

  @override
  DynamicPricingReport evaluate({
    required DeviceSnapshot device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
    bool isDemoData = false,
  }) {
    final fingerprint = _fingerprintService.compute(device.passive);

    final affluence = _evaluateAffluence(
      device: device,
      cloudProfile: cloudProfile,
    );
    final urgency = _evaluateUrgency(device: device);
    final exposure = _evaluateExposure(
      device: device,
      fingerprint: fingerprint,
      trackerAudit: trackerAudit,
      cloudProfile: cloudProfile,
    );

    final overallRiskScore = ((affluence.score * 0.35) +
            (urgency.score * 0.30) +
            (exposure.score * 0.35))
        .round()
        .clamp(0, 100);

    final personaHeadline = _buildPersonaHeadline(
      overallRiskScore: overallRiskScore,
      affluence: affluence.score,
      urgency: urgency.score,
      exposure: exposure.score,
    );

    final personaNarrative = _buildPersonaNarrative(
      overallRiskScore: overallRiskScore,
      affluence: affluence,
      urgency: urgency,
      exposure: exposure,
      hasActiveSignals: _hasActiveSignals(device.active),
      hasTrackerAudit: trackerAudit != null && trackerAudit.totalEvents > 0,
      hasCloudProfile: cloudProfile != null && cloudProfile.hasAnyData,
    );

    final actionableTips = _buildActionableTips(
      device: device,
      fingerprint: fingerprint,
      affluence: affluence,
      urgency: urgency,
      exposure: exposure,
      trackerAudit: trackerAudit,
      cloudProfile: cloudProfile,
    );

    return DynamicPricingReport(
      overallRiskScore: overallRiskScore,
      personaHeadline: personaHeadline,
      personaNarrative: personaNarrative,
      fingerprint: fingerprint,
      affluence: affluence,
      urgency: urgency,
      exposure: exposure,
      actionableTips: actionableTips,
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
      isDemoData: isDemoData,
    );
  }

  PricingDimensionScore _evaluateAffluence({
    required DeviceSnapshot device,
    required CloudProfileResult? cloudProfile,
  }) {
    final p = device.passive;
    final evidences = <EvidenceItem>[];
    int score = 32;

    // 1. Hardware tier classification (Module A)
    final combinedHardware =
        '${p.manufacturer} ${p.model} ${p.modelIdentifier}'.toLowerCase();
    final isApple =
        p.platform.toLowerCase() == 'ios' ||
        p.manufacturer.toLowerCase().contains('apple') ||
        combinedHardware.contains('iphone') ||
        combinedHardware.contains('ipad');

    final int hardwareDelta;
    final String hardwareTierText;
    final String hardwareInterpretation;

    if (_containsAny(combinedHardware, _ultraFlagshipKeywords)) {
      hardwareDelta = 32;
      hardwareTierText = '${p.manufacturer} ${p.model}（頂級旗艦機型）';
      hardwareInterpretation =
          '頂級旗艦硬體是電商、旅遊與叫車平台最常見的高消費力代理指標，演算法往往認定您對價差較不敏感，容易觸發較高起始報價或優先推薦高價房型／車型。';
    } else if (_containsAny(combinedHardware, _budgetKeywords)) {
      hardwareDelta = -14;
      hardwareTierText = '${p.manufacturer} ${p.model}（入門／平價機型）';
      hardwareInterpretation =
          '入門與平價機型在定價模型中通常被歸類為價格敏感客群，平台較傾向展示折扣優惠或基本方案以促進轉換。';
    } else if (_containsAny(combinedHardware, _flagshipKeywords) ||
        (isApple && combinedHardware.contains('pro'))) {
      hardwareDelta = 24;
      hardwareTierText = '${p.manufacturer} ${p.model}（中高階旗艦機型）';
      hardwareInterpretation =
          '旗艦級裝置代表較高可支配所得，動態定價系統常對這類用戶減少促銷補貼，並測試較高的願付價格上限。';
    } else if (isApple) {
      hardwareDelta = 15;
      hardwareTierText = '${p.manufacturer} ${p.model}（Apple 生態系裝置）';
      hardwareInterpretation =
          '多項市場實測顯示，iOS 裝置用戶平均客單價高於整體均值，部分訂房與訂閱服務會對 iOS 端給出較少折扣或更高基準價。';
    } else {
      hardwareDelta = 6;
      hardwareTierText = '${p.manufacturer} ${p.model}（中階主流機型）';
      hardwareInterpretation =
          '中階主流裝置屬於一般消費力基準區間，演算法會更依賴後續行為與跨站資料來微調報價。';
    }

    score += hardwareDelta;
    evidences.add(
      EvidenceItem(
        signalName: '裝置硬體等級',
        observedValue: hardwareTierText,
        impactPoints: hardwareDelta,
        pricingInterpretation: hardwareInterpretation,
        sourceModule: 'A',
      ),
    );

    // 2. Storage & RAM specs (Module A)
    if (p.totalStorageGb != null && p.totalStorageGb! > 0) {
      final storage = p.totalStorageGb!;
      if (storage >= 512) {
        score += 12;
        evidences.add(
          EvidenceItem(
            signalName: '高配儲存容量',
            observedValue: '$storage GB',
            impactPoints: 12,
            pricingInterpretation:
                '512GB 以上屬於高溢價加購規格，向定價模型釋放「願意為體驗升級付費」的強烈訊號。',
            sourceModule: 'A',
          ),
        );
      } else if (storage >= 256) {
        score += 7;
        evidences.add(
          EvidenceItem(
            signalName: '中高階儲存容量',
            observedValue: '$storage GB',
            impactPoints: 7,
            pricingInterpretation:
                '256GB 以上中高容量版本顯示具備一定硬體預算，會適度拉升演算法預估的消費層級。',
            sourceModule: 'A',
          ),
        );
      } else if (storage <= 64) {
        score -= 6;
        evidences.add(
          EvidenceItem(
            signalName: '入門儲存容量',
            observedValue: '$storage GB',
            impactPoints: -6,
            pricingInterpretation:
                '64GB 以下多屬基礎入門規格，演算法通常推估此裝置持有者對價格變動較敏感。',
            sourceModule: 'A',
          ),
        );
      }
    }

    if (p.totalMemoryMb != null && p.totalMemoryMb! > 0) {
      final memGb = (p.totalMemoryMb! / 1024).round();
      if (p.totalMemoryMb! >= 12000) {
        score += 8;
        evidences.add(
          EvidenceItem(
            signalName: '高規格記憶體（RAM）',
            observedValue: '約 $memGb GB（${p.totalMemoryMb} MB）',
            impactPoints: 8,
            pricingInterpretation:
                '12GB 以上 RAM 多搭載於高階旗艦機型，強化硬體層的「高消費力」推論。',
            sourceModule: 'A',
          ),
        );
      } else if (p.totalMemoryMb! <= 4096) {
        score -= 6;
        evidences.add(
          EvidenceItem(
            signalName: '入門記憶體（RAM）',
            observedValue: '約 $memGb GB（${p.totalMemoryMb} MB）',
            impactPoints: -6,
            pricingInterpretation:
                '4GB 以下 RAM 常見於入門款或舊世代裝置，會降低系統對用戶溢價承受度的評分。',
            sourceModule: 'A',
          ),
        );
      }
    }

    // 3. Active signals: installed high-spend app ecosystem (Module A)
    final active = device.active;
    if (active != null && active.installedApps.isNotEmpty) {
      int financeCount = 0;
      int travelCount = 0;
      int luxuryCount = 0;
      int foodDeliveryCount = 0;

      for (final app in active.installedApps) {
        final cat = app.category.toLowerCase();
        if (cat == 'finance') {
          financeCount++;
        } else if (cat == 'travel_transport') {
          travelCount++;
        } else if (cat == 'luxury_lifestyle') {
          luxuryCount++;
        } else if (cat == 'food_delivery') {
          foodDeliveryCount++;
        }
      }

      if (luxuryCount > 0 || financeCount > 0) {
        final delta = math.min(14, luxuryCount * 5 + financeCount * 3);
        score += delta;
        final parts = <String>[
          if (luxuryCount > 0) '精品生活 $luxuryCount 款',
          if (financeCount > 0) '金融投資 $financeCount 款',
        ];
        evidences.add(
          EvidenceItem(
            signalName: '高資產／消費類別 App 組合',
            observedValue: parts.join('、'),
            impactPoints: delta,
            pricingInterpretation:
                '同時安裝多款金融理財或精品生活 App，是廣告歸因 SDK 用於標記「高資產／高消費力受眾」的核心行為特徵。',
            sourceModule: 'A',
          ),
        );
      }

      if (travelCount > 0 || foodDeliveryCount > 0) {
        final delta = math.min(10, travelCount * 3 + foodDeliveryCount * 2);
        score += delta;
        final parts = <String>[
          if (travelCount > 0) '旅遊交通 $travelCount 款',
          if (foodDeliveryCount > 0) '即時外送 $foodDeliveryCount 款',
        ];
        evidences.add(
          EvidenceItem(
            signalName: '高頻便利消費 App 生態',
            observedValue: parts.join('、'),
            impactPoints: delta,
            pricingInterpretation:
                '高頻使用旅遊訂房、叫車與外送服務代表願為「時間便利性」付費，這類族群通常具有較低價格彈性。',
            sourceModule: 'A',
          ),
        );
      }
    }

    // 4. Cloud signals: Meta high-spend ad interests & Google shopping/travel intent (Module C)
    final meta = cloudProfile?.metaSummary;
    if (meta != null && meta.adInterests.isNotEmpty) {
      final matchedInterests = meta.adInterests
          .where((interest) =>
              _containsAny(interest.toLowerCase(), _affluentInterestKeywords))
          .toList();
      if (matchedInterests.isNotEmpty) {
        final delta = math.min(16, 4 + matchedInterests.length * 2);
        score += delta;
        final preview = matchedInterests.take(4).join('、');
        final suffix =
            matchedInterests.length > 4 ? ' 等 ${matchedInterests.length} 項' : '';
        evidences.add(
          EvidenceItem(
            signalName: 'Meta 廣告興趣高消費標籤',
            observedValue: '$preview$suffix',
            impactPoints: delta,
            pricingInterpretation:
                '演算法已將您貼上精品、商務旅遊或投資理財等高客單興趣標籤，廣告主與訂價系統可據此定向投放高毛利方案。',
            sourceModule: 'C',
          ),
        );
      }
    }

    final google = cloudProfile?.googleSummary;
    if (google != null && google.shoppingAndTravelSignals.isNotEmpty) {
      final signals = google.shoppingAndTravelSignals;
      final delta = math.min(12, 4 + signals.length * 2);
      score += delta;
      final preview = signals.take(3).join('、');
      final suffix = signals.length > 3 ? ' 等 ${signals.length} 筆' : '';
      evidences.add(
        EvidenceItem(
          signalName: 'Google 購物與旅遊高意圖搜尋',
          observedValue: '$preview$suffix',
          impactPoints: delta,
          pricingInterpretation:
              '近期主動搜尋機票、飯店或高單價商品代表已進入明確購買漏斗，平台常藉再行銷與動態報價收割高轉換意圖。',
          sourceModule: 'C',
        ),
      );
    }

    final clamped = score.clamp(0, 100);
    final levelLabel = _affluenceLevelLabel(clamped);
    final summary = _affluenceSummary(clamped, evidences.length);

    return PricingDimensionScore(
      id: 'affluence',
      title: '推估消費力指數',
      score: clamped,
      levelLabel: levelLabel,
      summary: summary,
      evidences: List<EvidenceItem>.unmodifiable(evidences),
    );
  }

  PricingDimensionScore _evaluateUrgency({required DeviceSnapshot device}) {
    final p = device.passive;
    final evidences = <EvidenceItem>[];
    int score = 15;

    // 1. Battery level & charging state (Module A)
    if (p.batteryLevel >= 0) {
      if (p.batteryLevel <= 20 && !p.isCharging) {
        score += 25;
        evidences.add(
          EvidenceItem(
            signalName: '低電量且未充電',
            observedValue: '${p.batteryLevel}%（未充電）',
            impactPoints: 25,
            pricingInterpretation:
                '經典叫車與即時訂房溢價情境：當電量低於 20% 且未接電源，用戶焦慮度升高、無暇跨平台比價，價格彈性大幅下降。',
            sourceModule: 'A',
          ),
        );
      } else if (p.batteryLevel <= 35 && !p.isCharging) {
        score += 12;
        evidences.add(
          EvidenceItem(
            signalName: '電量偏低且未充電',
            observedValue: '${p.batteryLevel}%（未充電）',
            impactPoints: 12,
            pricingInterpretation:
                '電量偏低可能縮短比價與猶豫時間，提高立即接受當前報價的機率。',
            sourceModule: 'A',
          ),
        );
      } else if (p.isCharging && p.batteryLevel >= 50) {
        score -= 8;
        evidences.add(
          EvidenceItem(
            signalName: '充電中且電量充裕',
            observedValue: '${p.batteryLevel}%（充電中）',
            impactPoints: -8,
            pricingInterpretation:
                '裝置正在充電且電量充足，顯示目前處於穩定環境，較有餘裕進行多方比價。',
            sourceModule: 'A',
          ),
        );
      } else if (p.batteryLevel >= 80) {
        score -= 4;
        evidences.add(
          EvidenceItem(
            signalName: '電量充裕',
            observedValue: '${p.batteryLevel}%${p.isCharging ? '（充電中）' : ''}',
            impactPoints: -4,
            pricingInterpretation:
                '高電量狀態無斷電焦慮，不會引發低電量情境下的衝動下單。',
            sourceModule: 'A',
          ),
        );
      }
    }

    if (p.isLowPowerMode) {
      score += 10;
      evidences.add(
        EvidenceItem(
          signalName: '低耗電／省電模式已開啟',
          observedValue: '已啟用省電模式',
          impactPoints: 10,
          pricingInterpretation:
              '系統省電模式是 App 可直接讀取的情境旗標，經常被視為「續航焦慮與趕時間」的輔助判別依據。',
          sourceModule: 'A',
        ),
      );
    }

    // 2. Network type (Module A)
    final net = p.networkType.trim().toLowerCase();
    if (net.contains('5g') ||
        net.contains('4g') ||
        net.contains('lte') ||
        net.contains('cellular') ||
        net.contains('mobile')) {
      score += 16;
      evidences.add(
        EvidenceItem(
          signalName: '行動網路連線環境',
          observedValue: p.networkType.toUpperCase(),
          impactPoints: 16,
          pricingInterpretation:
              '使用行動數據通常意味身處戶外或通勤途中，行動端下單的比價成本高，平台較容易維持高價或減少優惠券提示。',
          sourceModule: 'A',
        ),
      );
    } else if (net.contains('wifi') ||
        net.contains('wi-fi') ||
        net.contains('ethernet')) {
      score -= 6;
      evidences.add(
        EvidenceItem(
          signalName: '固定 Wi-Fi 連線環境',
          observedValue: p.networkType,
          impactPoints: -6,
          pricingInterpretation:
              'Wi-Fi 環境多為居家或辦公情境，用戶較容易切換裝置或開啟多分頁比價，價格彈性相對較高。',
          sourceModule: 'A',
        ),
      );
    }

    // 3. Motion state & GPS speed (Module A)
    switch (p.motionState) {
      case MotionState.inVehicle:
        score += 16;
        evidences.add(
          EvidenceItem(
            signalName: '裝置移動狀態',
            observedValue: p.motionState.labelZh,
            impactPoints: 16,
            pricingInterpretation:
                '乘車或高速移動情境下，用戶對當日訂房、交通轉乘或即時外送具強烈時間壓力，對價格波動的容忍度較高。',
            sourceModule: 'A',
          ),
        );
      case MotionState.walking:
        score += 10;
        evidences.add(
          EvidenceItem(
            signalName: '裝置移動狀態',
            observedValue: p.motionState.labelZh,
            impactPoints: 10,
            pricingInterpretation:
                '步行移動中往往伴隨即時定位需求（找餐廳、叫車、找住宿），操作螢幕時間短，較容易接受當下報價。',
            sourceModule: 'A',
          ),
        );
      case MotionState.stationary:
        score -= 5;
        evidences.add(
          EvidenceItem(
            signalName: '裝置移動狀態',
            observedValue: p.motionState.labelZh,
            impactPoints: -5,
            pricingInterpretation:
                '裝置處於靜止狀態，顯示當下沒有立即的移動壓力，較有利於冷靜比較價格。',
            sourceModule: 'A',
          ),
        );
      case MotionState.unknown:
        break;
    }

    final speed = device.active?.speedMetersPerSec;
    if (speed != null && speed > 2.0) {
      final delta = speed >= 8.0 ? 10 : 6;
      final kmh = (speed * 3.6).toStringAsFixed(1);
      score += delta;
      evidences.add(
        EvidenceItem(
          signalName: 'GPS 瞬時移動速度',
          observedValue: '${speed.toStringAsFixed(1)} m/s（約 $kmh km/h）',
          impactPoints: delta,
          pricingInterpretation:
              'GPS 速度超過 2 m/s 進一步證實您正在移動途中，即時型服務演算法常將高速移動視為低價格彈性訊號。',
          sourceModule: 'A',
        ),
      );
    }

    // 4. Local time of capturedAtMs using device timezone offset (Module A)
    final localTime = DateTime.fromMillisecondsSinceEpoch(
      p.capturedAtMs,
      isUtc: true,
    ).add(Duration(minutes: p.timezoneOffsetMinutes));
    final hour = localTime.hour;
    final minute = localTime.minute;
    final minutesOfDay = hour * 60 + minute;
    final formattedTime =
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

    final isLateNight = hour >= 22 || hour < 5;
    final isMorningRush =
        minutesOfDay >= (7 * 60 + 30) && minutesOfDay <= (9 * 60 + 30);
    final isEveningRush =
        minutesOfDay >= (17 * 60 + 30) && minutesOfDay <= (19 * 60 + 30);

    if (isLateNight) {
      score += 16;
      evidences.add(
        EvidenceItem(
          signalName: '深夜高溢價時段',
          observedValue: '當地時間 $formattedTime（22:00–05:00）',
          impactPoints: 16,
          pricingInterpretation:
              '深夜時段大眾運輸與實體替代選擇大幅減少，叫車、外送與當晚訂房皆屬於高加成、低彈性的典型時段。',
          sourceModule: 'A',
        ),
      );
    } else if (isMorningRush || isEveningRush) {
      score += 12;
      evidences.add(
        EvidenceItem(
          signalName: '通勤尖峰時段',
          observedValue: '當地時間 $formattedTime（尖峰時段）',
          impactPoints: 12,
          pricingInterpretation:
              '上下班尖峰時段需求高度集中，叫車與外送平台的動態加成係數通常顯著上升。',
          sourceModule: 'A',
        ),
      );
    } else {
      evidences.add(
        EvidenceItem(
          signalName: '當地時段分析',
          observedValue: '當地時間 $formattedTime（一般離峰時段）',
          impactPoints: 0,
          pricingInterpretation:
              '目前處於日間一般離峰時段，沒有明顯的深夜或通勤尖峰加成壓力。',
          sourceModule: 'A',
        ),
      );
    }

    // 5. Recent active usage of travel/ride/food delivery apps (Module A)
    final active = device.active;
    if (active != null && active.recentUsage.isNotEmpty) {
      final urgentCategoriesByPkg = <String, String>{};
      for (final app in active.installedApps) {
        final cat = app.category.toLowerCase();
        if (cat == 'travel_transport' || cat == 'food_delivery') {
          urgentCategoriesByPkg[app.packageName.toLowerCase()] = cat;
        }
      }

      final matchedUsage = active.recentUsage.where((usage) {
        final pkg = usage.packageName.toLowerCase();
        final name = usage.appName.toLowerCase();
        final isCategoryMatch = urgentCategoriesByPkg.containsKey(pkg);
        final isKeywordMatch =
            _containsAny(pkg, _urgentAppKeywords) ||
            _containsAny(name, _urgentAppKeywords);
        final isRecentOrMeaningful =
            usage.totalForegroundMs >= 60 * 1000 ||
            (p.capturedAtMs - usage.lastTimeUsedMs).abs() <=
                6 * 60 * 60 * 1000;
        return (isCategoryMatch || isKeywordMatch) && isRecentOrMeaningful;
      }).toList();

      if (matchedUsage.isNotEmpty) {
        final delta = math.min(14, 6 + matchedUsage.length * 4);
        score += delta;
        final names = matchedUsage
            .map((u) => u.appName.isNotEmpty ? u.appName : u.packageName)
            .toSet()
            .take(3)
            .join('、');
        evidences.add(
          EvidenceItem(
            signalName: '近期高頻使用叫車／訂房／外送 App',
            observedValue: '$names（共 ${matchedUsage.length} 項活躍紀錄）',
            impactPoints: delta,
            pricingInterpretation:
                '近期頻繁開啟即時交易型 App，顯示您正處於高度交易意圖窗口，跨 App 歸因容易觸發即時定價與緊迫感行銷。',
            sourceModule: 'A',
          ),
        );
      }
    }

    final clamped = score.clamp(0, 100);
    return PricingDimensionScore(
      id: 'urgency',
      title: '當下急迫性／低價格彈性風險',
      score: clamped,
      levelLabel: _urgencyLevelLabel(clamped),
      summary: _urgencySummary(clamped),
      evidences: List<EvidenceItem>.unmodifiable(evidences),
    );
  }

  PricingDimensionScore _evaluateExposure({
    required DeviceSnapshot device,
    required DeviceFingerprintResult fingerprint,
    required TrackerAuditResult? trackerAudit,
    required CloudProfileResult? cloudProfile,
  }) {
    final evidences = <EvidenceItem>[];
    int score = 10;

    // 1. Device fingerprint entropy (Module A — always available at Level 0!)
    final bits = fingerprint.estimatedEntropyBits;
    final int fpDelta;
    final String fpInterpretation;
    if (bits >= 24.0) {
      fpDelta = 24;
      fpInterpretation =
          '被動軟硬體特徵組合資訊熵超過 24 bits（理論空間逾千萬種組合），即使未授與權限或清除 Cookie，追蹤 SDK 仍極易跨 App 鎖定同一裝置。';
    } else if (bits >= 18.0) {
      fpDelta = 18;
      fpInterpretation =
          '裝置指紋具備高度可辨識度，足以在無廣告 ID 的環境下協助跨平台機率性歸因與用戶畫像串聯。';
    } else if (bits >= 12.0) {
      fpDelta = 12;
      fpInterpretation =
          '基礎裝置硬體與語系參數已可縮小受眾範圍，配合 IP 或登入帳號即可建立穩定追蹤檔案。';
    } else {
      fpDelta = 6;
      fpInterpretation = '目前暴露的被動裝置指紋特徵相對有限，單靠硬體指紋直接鎖定的難度較高。';
    }
    score += fpDelta;
    evidences.add(
      EvidenceItem(
        signalName: '零權限裝置指紋資訊熵',
        observedValue:
            '${bits.toStringAsFixed(1)} bits（${fingerprint.uniquenessTier}）',
        impactPoints: fpDelta,
        pricingInterpretation: fpInterpretation,
        sourceModule: 'A',
      ),
    );

    // Private DNS awareness (Module A)
    final dnsMode = device.passive.privateDnsMode.trim().toLowerCase();
    if (dnsMode == 'off' || dnsMode == 'none') {
      score += 4;
      evidences.add(
        EvidenceItem(
          signalName: '私有加密 DNS 狀態',
          observedValue: '未啟用（$dnsMode）',
          impactPoints: 4,
          pricingInterpretation:
              '未啟用加密私有 DNS（DoT/DoH）代表網域查詢採明文傳輸，易遭網路層分析連線偏好與消費習慣。',
          sourceModule: 'A',
        ),
      );
    } else if (dnsMode == 'strict' || dnsMode == 'on') {
      score -= 3;
      evidences.add(
        EvidenceItem(
          signalName: '私有加密 DNS 狀態',
          observedValue: '嚴格加密模式（$dnsMode）',
          impactPoints: -3,
          pricingInterpretation:
              '已啟用加密私有 DNS，可有效防止外部網路竊聽查詢網域，降低部分 ISP 層級的流量畫像風險。',
          sourceModule: 'A',
        ),
      );
    }

    // 2. Module B: Tracker Audit
    if (trackerAudit != null && trackerAudit.totalEvents > 0) {
      final ratio = trackerAudit.trackerRatio;
      final pct = (ratio * 100).toStringAsFixed(1);
      final int ratioDelta;
      if (ratio >= 0.40) {
        ratioDelta = 18;
      } else if (ratio >= 0.20) {
        ratioDelta = 12;
      } else if (ratio >= 0.05) {
        ratioDelta = 6;
      } else if (trackerAudit.trackerEvents > 0) {
        ratioDelta = 3;
      } else {
        ratioDelta = 0;
      }

      if (ratioDelta > 0) {
        score += ratioDelta;
        evidences.add(
          EvidenceItem(
            signalName: '網路追蹤連線佔比（${trackerAudit.sourceLabel}）',
            observedValue:
                '$pct%（${trackerAudit.trackerEvents} / ${trackerAudit.totalEvents} 筆，涵蓋 ${trackerAudit.uniqueTrackerDomains} 個追蹤網域）',
            impactPoints: ratioDelta,
            pricingInterpretation:
                '高比例連線流向第三方追蹤網域，意味著您的瀏覽、比價與 App 操作行為正即時匯入跨平台受眾資料庫。',
            sourceModule: 'B',
          ),
        );
      }

      if (trackerAudit.topEntities.isNotEmpty) {
        final highRiskEntities = trackerAudit.topEntities.where((e) {
          final lowerEntity = e.entity.toLowerCase();
          final isNamedHighRisk = _containsAny(
            lowerEntity,
            _highRiskTrackerEntities,
          );
          final isRiskyCategory = e.categories.any(
            (c) =>
                c.contains('Advertising') ||
                c.contains('Data Broker') ||
                c.contains('Attribution') ||
                c.contains('Retargeting') ||
                c.contains('Fingerprinting') ||
                c.contains('Personalization'),
          );
          return isNamedHighRisk ||
              isRiskyCategory ||
              e.maxFingerprintingScore >= 3;
        }).toList();

        final entityDelta = math.min(
          24,
          trackerAudit.topEntities.length * 2 + highRiskEntities.length * 2,
        );
        score += entityDelta;

        final topNames = (highRiskEntities.isNotEmpty
                ? highRiskEntities
                : trackerAudit.topEntities)
            .take(5)
            .map((e) => e.entity)
            .join('、');

        evidences.add(
          EvidenceItem(
            signalName: '高風險廣告科技／資料仲介／指紋追蹤實體',
            observedValue:
                '共偵測 ${trackerAudit.topEntities.length} 家實體（高風險 ${highRiskEntities.length} 家：$topNames）',
            impactPoints: entityDelta,
            pricingInterpretation:
                '包含再行銷（Retargeting）、跨 App 歸因或裝置指紋識別商，這些實體正是串接「多平台比價痕跡」與動態定價模型的核心管線。',
            sourceModule: 'B',
          ),
        );
      }
    }

    // 3. Module C: Cloud Data Exports
    final meta = cloudProfile?.metaSummary;
    if (meta != null && !meta.isEmpty) {
      if (meta.offMetaCompanies.isNotEmpty) {
        final companyCount = meta.offMetaCompanies.length;
        final delta = math.min(16, 4 + companyCount * 2);
        score += delta;
        final preview = meta.offMetaCompanies
            .take(4)
            .map((c) => c.companyName)
            .join('、');
        evidences.add(
          EvidenceItem(
            signalName: 'Off-Meta 外部企業行為回傳',
            observedValue:
                '$companyCount 家企業回傳共 ${meta.totalOffMetaEvents} 筆事件（如 $preview）',
            impactPoints: delta,
            pricingInterpretation:
                '即使未開啟社群 App，電商與訂房網站仍透過伺服器端 API 或 Pixel 回傳您的加購與結帳行為，讓跨平台消費畫像高度透明。',
            sourceModule: 'C',
          ),
        );
      }

      if (meta.customAudienceAdvertisers.isNotEmpty) {
        final advCount = meta.customAudienceAdvertisers.length;
        final delta = math.min(14, 4 + advCount * 2);
        score += delta;
        final preview = meta.customAudienceAdvertisers.take(4).join('、');
        evidences.add(
          EvidenceItem(
            signalName: '自訂受眾名單廣告主（雜湊個資比對）',
            observedValue: '$advCount 家廣告主持有比對名單（如 $preview）',
            impactPoints: delta,
            pricingInterpretation:
                '這些企業已將您的雜湊 Email 或手機號碼上傳建立精準受眾，使您在不同裝置與瀏覽器間仍會被辨識為同一熟客或高價值客群。',
            sourceModule: 'C',
          ),
        );
      }

      if (meta.adInterests.isNotEmpty) {
        final interestCount = meta.adInterests.length;
        final delta = math.min(10, 2 + (interestCount / 3).ceil());
        score += delta;
        evidences.add(
          EvidenceItem(
            signalName: '社群推論廣告興趣標籤量',
            observedValue: '共 $interestCount 項商業興趣標籤',
            impactPoints: delta,
            pricingInterpretation:
                '龐大的商業興趣標籤庫代表平台對您的生活型態與消費偏好掌握度極高，易於細分分群定價。',
            sourceModule: 'C',
          ),
        );
      }
    }

    final google = cloudProfile?.googleSummary;
    if (google != null && !google.isEmpty) {
      final delta = math.min(
        10,
        3 +
            (google.locationPointCount > 0 ? 4 : 0) +
            (google.totalActivityRecords >= 50 ? 3 : 1),
      );
      score += delta;
      evidences.add(
        EvidenceItem(
          signalName: 'Google Takeout 搜尋與定位足跡',
          observedValue:
              '活動紀錄 ${google.totalActivityRecords} 筆、定位點 ${google.locationPointCount} 筆（約 ${google.estimatedUniquePlaces} 個常去地點）',
          impactPoints: delta,
          pricingInterpretation:
              '長期搜尋意圖結合常去商圈／機場等地理足跡，可精準反推居住水準、出差頻率與即時消費場景。',
          sourceModule: 'C',
        ),
      );
    }

    final clamped = score.clamp(0, 100);
    return PricingDimensionScore(
      id: 'exposure',
      title: '跨平台追蹤與資料流通暴露度',
      score: clamped,
      levelLabel: _exposureLevelLabel(clamped),
      summary: _exposureSummary(
        clamped,
        hasModuleB: trackerAudit != null && trackerAudit.totalEvents > 0,
        hasModuleC: cloudProfile != null && cloudProfile.hasAnyData,
      ),
      evidences: List<EvidenceItem>.unmodifiable(evidences),
    );
  }

  String _buildPersonaHeadline({
    required int overallRiskScore,
    required int affluence,
    required int urgency,
    required int exposure,
  }) {
    if (affluence >= 65 && urgency >= 60 && exposure >= 60) {
      return '高消費力・急迫移動型高溢價目標';
    }
    if (affluence >= 65 && urgency >= 60) {
      return '高消費力・急迫情境易溢價客群';
    }
    if (affluence >= 65 && exposure >= 60) {
      return '高淨值畫像・跨平台精準再行銷目標';
    }
    if (urgency >= 60 && exposure >= 60) {
      return '高度曝光・低彈性即時下單風險群';
    }
    if (exposure >= 60) {
      return '高度曝光・精打細算型比價用戶';
    }
    if (affluence >= 65) {
      return '旗艦硬體畫像・潛在高價測試對象';
    }
    if (urgency >= 60) {
      return '當下急迫情境・短期議價劣勢狀態';
    }
    if (overallRiskScore >= 40) {
      return '中度風險・動態定價觀察對象';
    }
    return '低度暴露・潛在觀察名單';
  }

  String _buildPersonaNarrative({
    required int overallRiskScore,
    required PricingDimensionScore affluence,
    required PricingDimensionScore urgency,
    required PricingDimensionScore exposure,
    required bool hasActiveSignals,
    required bool hasTrackerAudit,
    required bool hasCloudProfile,
  }) {
    final layers = <String>[
      '模組 A 裝置被動訊號${hasActiveSignals ? '與主動授權行為' : '（零權限基準）'}',
      if (hasTrackerAudit) '模組 B 網路追蹤稽核',
      if (hasCloudProfile) '模組 C 雲端資料匯出',
    ];

    final missingLayers = <String>[
      if (!hasTrackerAudit) '模組 B 網路追蹤稽核',
      if (!hasCloudProfile) '模組 C Meta／Google 資料匯出',
    ];

    final riskSummary = overallRiskScore >= 70
        ? '目前整體動態定價風險偏高（$overallRiskScore / 100），演算法同時掌握了較強的消費力指標、情境壓力或跨平台追蹤足跡，屬於高機率收到「較少折扣或較高報價」的受眾區間。'
        : overallRiskScore >= 45
            ? '目前整體動態定價風險屬中等（$overallRiskScore / 100），部分硬體規格、當下情境或跨站追蹤訊號已足以讓平台進行差異化報價測試。'
            : '目前整體動態定價風險偏低（$overallRiskScore / 100），現有訊號中尚未呈現明顯的高溢價壓力，但仍建議留意特定尖峰或跨站比價情境。';

    final dimensionHighlight =
        '三個維度分別為：推估消費力 ${affluence.score} 分（${affluence.levelLabel}）、'
        '當下急迫性 ${urgency.score} 分（${urgency.levelLabel}）、'
        '追蹤暴露度 ${exposure.score} 分（${exposure.levelLabel}）。';

    final coverageNote = missingLayers.isEmpty
        ? '本次評估已完整結合 ${layers.join('、')} 三層證據，畫像完整度高。'
        : '本次評估依據 ${layers.join('、')} 產出；若後續補齊 ${missingLayers.join('與')}，可進一步揭露隱藏的跨平台廣告歸因與資料流通全貌。';

    return '$riskSummary$dimensionHighlight$coverageNote';
  }

  List<String> _buildActionableTips({
    required DeviceSnapshot device,
    required DeviceFingerprintResult fingerprint,
    required PricingDimensionScore affluence,
    required PricingDimensionScore urgency,
    required PricingDimensionScore exposure,
    required TrackerAuditResult? trackerAudit,
    required CloudProfileResult? cloudProfile,
  }) {
    final tips = <String>[];
    final p = device.passive;
    final net = p.networkType.toLowerCase();

    if ((p.batteryLevel >= 0 && p.batteryLevel <= 25 && !p.isCharging) ||
        p.isLowPowerMode) {
      tips.add(
        '【避開低電量下單】偵測到電量偏低或開啟省電模式：叫車、訂房或購票前建議先充電，或暫借電量充裕的裝置比價，避免在低價格彈性情境下被演算法收割。',
      );
    }

    if (net.contains('5g') ||
        net.contains('4g') ||
        net.contains('lte') ||
        net.contains('cellular') ||
        p.motionState == MotionState.inVehicle ||
        p.motionState == MotionState.walking) {
      tips.add(
        '【切換 Wi-Fi 與無痕比價】目前處於行動網路或移動情境：下單高單價機票與飯店前，建議改用居家 Wi-Fi 搭配無痕視窗或桌面版網頁再次查價，常可消除行動端溢價。',
      );
    }

    final localTime = DateTime.fromMillisecondsSinceEpoch(
      p.capturedAtMs,
      isUtc: true,
    ).add(Duration(minutes: p.timezoneOffsetMinutes));
    if (localTime.hour >= 22 ||
        localTime.hour < 5 ||
        (localTime.hour >= 7 && localTime.hour <= 9) ||
        (localTime.hour >= 17 && localTime.hour <= 19)) {
      tips.add(
        '【尖峰／深夜雙平台比價】目前屬高溢價時段：叫車或訂餐時建議同時比對至少兩個平台，或提前預約固定費率車資，降低即時動態加成衝擊。',
      );
    }

    final meta = cloudProfile?.metaSummary;
    if (meta != null &&
        (meta.offMetaCompanies.isNotEmpty ||
            meta.customAudienceAdvertisers.isNotEmpty)) {
      tips.add(
        '【清除 Off-Meta 外部回傳活動】前往 Meta「帳號管理中心 → 你的資訊和權限 → Meta 技術以外的動態」，清除歷史紀錄並中斷未來連結，減少電商與訂房站點回傳您的消費行為。',
      );
    }

    if ((trackerAudit != null && trackerAudit.trackerEvents > 0) ||
        exposure.score >= 55) {
      tips.add(
        '【限制跨 App 追蹤與廣告 ID】於系統隱私設定關閉「允許 App 要求追蹤（ATT）」或刪除／重設 Android 廣告 ID，並於瀏覽器啟用防追蹤保護，降低 Criteo、AppsFlyer 等跨站歸因精準度。',
      );
    }

    if (p.privateDnsMode.toLowerCase() == 'strict') {
      tips.add(
        '【私有 DNS 稽核提醒】您已開啟嚴格私有 DNS，有助於保護平時隱私；若要在 Android 上執行本機 VPN DNS 追蹤稽核，需暫時將私有 DNS 切回「自動／關閉」，稽核完畢後再恢復啟用。',
      );
    } else if (fingerprint.estimatedEntropyBits >= 20.0) {
      tips.add(
        '【降低瀏覽器與裝置指紋識別】裝置指紋獨特性高（${fingerprint.estimatedEntropyBits.toStringAsFixed(1)} bits），查詢機票或高價商品時建議使用具備抗指紋機制的瀏覽器（如 Firefox Strict 或 Brave）且不登入會員先行比價。',
      );
    }

    if (affluence.score >= 60) {
      tips.add(
        '【破除旗艦機／會員溢價】高階硬體常收到較少新客折扣：建議比較「未登入網頁版」與「App 內價格」，結帳前再決定是否登入帳號套用點數，避免系統直接隱藏公開優惠。',
      );
    }

    // Pad with high-value universal countermeasures if fewer than 4 tips triggered
    const fallbackTips = <String>[
      '【關閉個人化廣告設定】定期前往 Google「我的廣告中心」與 Meta 廣告偏好設定關閉個人化廣告，並刪除過期的旅遊與高單價商業興趣標籤。',
      '【跨裝置與網頁版交叉驗證】預訂機票、飯店或訂閱服務前，養成同時比對「App 價格」與「桌面無痕瀏覽器價格」的習慣，避免單一通路差異定價。',
      '【減少購物車停留誘因測試】部分電商會針對反覆查看同一商品的用戶調高或鎖定價格，比價階段可先記錄品名與截圖，確認最低價再一次完成結帳。',
      '【定期檢視 App 權限與網路稽核】定期檢查非必要 App 的定位與背景追蹤權限，並透過本機 DNS 監測或 iOS 隱私權報告追蹤資料外流對象。',
    ];

    for (final tip in fallbackTips) {
      if (tips.length >= 4) break;
      if (!tips.contains(tip)) {
        tips.add(tip);
      }
    }

    return List<String>.unmodifiable(tips.take(6));
  }

  bool _hasActiveSignals(ActiveDeviceSignals? active) {
    if (active == null) return false;
    return active.locationPermissionGranted ||
        active.usageStatsGranted ||
        active.installedApps.isNotEmpty ||
        active.recentUsage.isNotEmpty ||
        active.speedMetersPerSec != null;
  }

  bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }

  String _affluenceLevelLabel(int score) {
    if (score >= 75) return '高溢價目標';
    if (score >= 50) return '中高消費力';
    if (score >= 30) return '一般消費力';
    return '價格敏感型';
  }

  String _affluenceSummary(int score, int evidenceCount) {
    if (score >= 75) {
      return '綜合 $evidenceCount 項訊號顯示您極可能被演算法歸類為高願付價格客群，容易遇到較高起跳報價或折扣縮水。';
    }
    if (score >= 50) {
      return '綜合 $evidenceCount 項訊號顯示具備中高消費力特徵，部分高毛利品類可能針對此畫像測試較高報價。';
    }
    if (score >= 30) {
      return '綜合 $evidenceCount 項訊號屬於一般主流消費區間，平台對您的價格策略較偏向常態市場價。';
    }
    return '綜合 $evidenceCount 項訊號傾向價格敏感客群，平台多會以折扣或入門方案為主以促進成交。';
  }

  String _urgencyLevelLabel(int score) {
    if (score >= 70) return '極高急迫性';
    if (score >= 45) return '中度急迫性';
    if (score >= 25) return '輕度風險';
    return '從容比價狀態';
  }

  String _urgencySummary(int score) {
    if (score >= 70) {
      return '當下多項即時情境（電量、行動網路、移動狀態或尖峰時段）同時拉高急迫性，處於極低價格彈性狀態，建議暫緩衝動下單。';
    }
    if (score >= 45) {
      return '目前具備一定行動或時段急迫性，即時型服務（叫車、外送、當日訂房）較可能出現動態溢價。';
    }
    if (score >= 25) {
      return '當下情境急迫性偏低，僅存在少數次要波動因素，整體仍保有合理比價空間。';
    }
    return '目前電量、網路與靜止情境皆有利於冷靜比價，處於議價優勢狀態。';
  }

  String _exposureLevelLabel(int score) {
    if (score >= 70) return '高度跨平台曝光';
    if (score >= 45) return '中度資料流通';
    if (score >= 25) return '輕度追蹤風險';
    return '低度暴露';
  }

  String _exposureSummary(
    int score, {
    required bool hasModuleB,
    required bool hasModuleC,
  }) {
    if (score >= 70) {
      return '您的裝置指紋、網路追蹤連線與雲端資料流通均顯示高度曝光，跨平台演算法幾乎可無縫串聯您的消費意圖。';
    }
    if (score >= 45) {
      return '已偵測到明顯的裝置識別特徵或第三方追蹤活動，建議逐步清理廣告興趣與跨站回傳設定。';
    }
    if (!hasModuleB && !hasModuleC) {
      return '目前僅依據零權限裝置指紋估算基礎暴露度；匯入網路追蹤稽核（模組 B）或雲端資料（模組 C）後可檢視完整流通風險。';
    }
    return '目前觀測到的追蹤實體與外部資料回傳量相對可控，仍建議維持基本防追蹤習慣。';
  }
}
