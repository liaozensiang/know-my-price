import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../contracts/service_contracts.dart';
import '../models/models.dart';
import 'ios_privacy_report_parser.dart';

/// Local-first parser for Meta (Facebook/Instagram) exports, Google Takeout
/// archives, and iOS App Privacy Reports imported from `.json`, `.ndjson`, or `.zip`.
class DefaultCloudExportParser implements CloudExportParser {
  const DefaultCloudExportParser({
    this.iosParser = const DefaultIosPrivacyReportParser(),
  });

  static const int maxExtractFileBytes = 30 * 1024 * 1024; // 30 MB
  static const int _maxFallbackSmallZipJsonBytes = 5 * 1024 * 1024; // 5 MB
  static const int _maxFallbackSmallZipFiles = 20;
  static const int _maxTopKeywords = 30;
  static const int _maxHighIntentSignals = 30;

  final IosPrivacyReportParser iosParser;

  /// Fixes Facebook/Meta's UTF-8-encoded-as-Latin1 mojibake strings safely.
  ///
  /// Only re-decodes when:
  /// 1. Every code unit is in the Latin-1 range (`<= 0xFF`),
  /// 2. At least one code unit is non-ASCII (`>= 0x80`), and
  /// 3. The resulting bytes form a strictly valid UTF-8 sequence.
  ///
  /// Already-valid Unicode/Chinese strings and valid Latin-1 characters that do
  /// not form UTF-8 multibyte sequences are preserved untouched.
  static String decodeMetaString(String input) {
    if (input.isEmpty) return input;

    var hasHighLatin1 = false;
    for (var i = 0; i < input.length; i++) {
      final cu = input.codeUnitAt(i);
      if (cu > 0xFF) {
        // Already contains non-Latin1 Unicode characters (e.g. CJK).
        return input;
      }
      if (cu >= 0x80) {
        hasHighLatin1 = true;
      }
    }

    if (!hasHighLatin1) {
      return input;
    }

    try {
      final bytes = input.codeUnits;
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return input;
    }
  }

  @override
  MetaExportSummary parseMetaJsonMap(Map<String, String> fileNameToContent) {
    final adInterests = <String>{};
    final offMetaAccs = <String, _OffMetaAccumulator>{};
    final customAudienceAdvertisers = <String>{};
    final parsedFiles = <String>[];

    for (final entry in fileNameToContent.entries) {
      final fileName = entry.key;
      final content = _stripBom(entry.value).trim();
      if (content.isEmpty) continue;

      dynamic decoded;
      try {
        decoded = jsonDecode(content);
      } on FormatException {
        continue;
      }

      final lowerName = fileName.toLowerCase();
      var contributed = false;

      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);

        // 1. Ad interests: topics / topics_v2 / label_values
        if (_extractMetaInterestsFromMap(map, lowerName, adInterests)) {
          contributed = true;
        }

        // 2. Off-Meta / Off-Facebook activity
        if (_extractOffMetaFromMap(map, offMetaAccs)) {
          contributed = true;
        }

        // 3. Custom audience advertisers
        if (_extractMetaAdvertisersFromMap(
          map,
          lowerName,
          customAudienceAdvertisers,
        )) {
          contributed = true;
        }
      } else if (decoded is List) {
        // Newer Meta exports occasionally place label_values objects in a root array.
        final isInterestFile =
            lowerName.contains('ads_interest') ||
            lowerName.contains('ad_interest') ||
            lowerName.contains('your_topics');
        final isAdvertiserFile =
            lowerName.contains('advertiser') ||
            lowerName.contains('custom_audience');

        for (final item in decoded) {
          if (item is Map) {
            final itemMap = Map<String, dynamic>.from(item);
            if (_extractMetaInterestsFromMap(
              itemMap,
              lowerName,
              adInterests,
              forceLabelValues: isInterestFile,
            )) {
              contributed = true;
            }
            if (_extractOffMetaFromMap(itemMap, offMetaAccs)) {
              contributed = true;
            }
            if (_extractMetaAdvertisersFromMap(
              itemMap,
              lowerName,
              customAudienceAdvertisers,
            )) {
              contributed = true;
            }
            if (isAdvertiserFile && itemMap['advertiser_name'] is String) {
              final cleaned = decodeMetaString(
                itemMap['advertiser_name'] as String,
              ).trim();
              if (cleaned.isNotEmpty) {
                customAudienceAdvertisers.add(cleaned);
                contributed = true;
              }
            }
          } else if (item is String && isInterestFile) {
            final cleaned = decodeMetaString(item).trim();
            if (cleaned.isNotEmpty) {
              adInterests.add(cleaned);
              contributed = true;
            }
          } else if (item is String && isAdvertiserFile) {
            final cleaned = decodeMetaString(item).trim();
            if (cleaned.isNotEmpty) {
              customAudienceAdvertisers.add(cleaned);
              contributed = true;
            }
          }
        }
      }

      if (contributed) {
        parsedFiles.add(fileName);
      }
    }

    final companies = offMetaAccs.values.map((e) => e.build()).toList()
      ..sort((a, b) {
        final cntCmp = b.eventCount.compareTo(a.eventCount);
        if (cntCmp != 0) return cntCmp;
        return a.companyName.compareTo(b.companyName);
      });

    final totalOffMetaEvents = companies.fold<int>(
      0,
      (sum, item) => sum + item.eventCount,
    );

    return MetaExportSummary(
      adInterests: adInterests.toList(),
      offMetaCompanies: companies,
      customAudienceAdvertisers: customAudienceAdvertisers.toList(),
      totalOffMetaEvents: totalOffMetaEvents,
      parsedFiles: parsedFiles,
      parsedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  bool _extractMetaInterestsFromMap(
    Map<String, dynamic> map,
    String lowerFileName,
    Set<String> out, {
    bool forceLabelValues = false,
  }) {
    var added = false;
    final before = out.length;

    for (final key in const ['topics_v2', 'topics', 'inferred_topics_v2']) {
      final raw = map[key];
      if (raw is List) {
        for (final item in raw) {
          _extractInterestEntry(item, out);
        }
      }
    }

    final labelValues = map['label_values'];
    if (labelValues is List) {
      final looksLikeInterests = forceLabelValues ||
          lowerFileName.contains('interest') ||
          lowerFileName.contains('topic') ||
          _labelValuesLooksLikeInterests(labelValues);
      if (looksLikeInterests) {
        _extractFromLabelValues(labelValues, out);
      }
    }

    if (out.length > before) {
      added = true;
    }
    return added;
  }

  bool _labelValuesLooksLikeInterests(List<dynamic> labelValues) {
    for (final entry in labelValues) {
      if (entry is Map) {
        final label = (entry['label'] as String?)?.toLowerCase() ?? '';
        if (label.contains('interest') ||
            label.contains('topic') ||
            label.contains('興趣') ||
            label.contains('主題')) {
          return true;
        }
      }
    }
    return false;
  }

  void _extractFromLabelValues(List<dynamic> labelValues, Set<String> out) {
    for (final entry in labelValues) {
      if (entry is! Map) continue;
      final value = entry['value'];
      if (value is String) {
        final cleaned = decodeMetaString(value).trim();
        if (cleaned.isNotEmpty) out.add(cleaned);
      }
      final vec = entry['vec'];
      if (vec is List) {
        for (final v in vec) {
          _extractInterestEntry(v, out);
        }
      }
      final dict = entry['dict'];
      if (dict is List) {
        for (final d in dict) {
          if (d is Map) {
            final nested = d['label_values'];
            if (nested is List) {
              _extractFromLabelValues(nested, out);
            } else {
              _extractInterestEntry(d, out);
            }
          }
        }
      }
    }
  }

  void _extractInterestEntry(dynamic item, Set<String> out) {
    if (item is String) {
      final cleaned = decodeMetaString(item).trim();
      if (cleaned.isNotEmpty) out.add(cleaned);
      return;
    }
    if (item is Map) {
      for (final k in const ['name', 'value', 'title', 'topic']) {
        final val = item[k];
        if (val is String) {
          final cleaned = decodeMetaString(val).trim();
          if (cleaned.isNotEmpty) {
            out.add(cleaned);
            return;
          }
        }
      }
      final stringMapData = item['string_map_data'];
      if (stringMapData is Map) {
        for (final v in stringMapData.values) {
          if (v is Map && v['value'] is String) {
            final cleaned = decodeMetaString(v['value'] as String).trim();
            if (cleaned.isNotEmpty) out.add(cleaned);
          }
        }
      }
    }
  }

  bool _extractOffMetaFromMap(
    Map<String, dynamic> map,
    Map<String, _OffMetaAccumulator> out,
  ) {
    var contributed = false;
    for (final key in const [
      'off_facebook_activity_v2',
      'off_facebook_activity',
      'your_activity_off_meta_technologies',
      'apps_and_websites_off_of_facebook',
    ]) {
      final raw = map[key];
      if (raw is! List) continue;

      for (final item in raw) {
        if (item is! Map) continue;
        final rawName = (item['name'] as String?)?.trim();
        if (rawName == null || rawName.isEmpty) continue;

        final companyName = decodeMetaString(rawName).trim();
        if (companyName.isEmpty) continue;

        final acc = out.putIfAbsent(
          companyName,
          () => _OffMetaAccumulator(companyName),
        );

        final rawEvents = item['events'];
        if (rawEvents is List && rawEvents.isNotEmpty) {
          for (final ev in rawEvents) {
            acc.eventCount += 1;
            if (ev is Map) {
              final type = (ev['type'] as String?)?.trim();
              if (type != null && type.isNotEmpty) {
                acc.eventTypes.add(decodeMetaString(type));
              }
              final tsMs = _parseTimestampMs(ev['timestamp']);
              if (tsMs != null &&
                  (acc.lastEventTimestampMs == null ||
                      tsMs > acc.lastEventTimestampMs!)) {
                acc.lastEventTimestampMs = tsMs;
              }
            }
          }
        } else {
          final explicitCount = (item['event_count'] as num?)?.toInt() ?? 1;
          acc.eventCount += explicitCount > 0 ? explicitCount : 1;
          final tsMs = _parseTimestampMs(item['timestamp']);
          if (tsMs != null &&
              (acc.lastEventTimestampMs == null ||
                  tsMs > acc.lastEventTimestampMs!)) {
            acc.lastEventTimestampMs = tsMs;
          }
        }
        contributed = true;
      }
    }
    return contributed;
  }

  bool _extractMetaAdvertisersFromMap(
    Map<String, dynamic> map,
    String lowerFileName,
    Set<String> out,
  ) {
    final before = out.length;
    for (final key in const [
      'custom_audiences_all_types_v2',
      'custom_audiences_v2',
      'custom_audiences',
      'advertisers',
      'advertisers_using_your_activity_or_information',
      'ig_custom_audiences_all_types',
    ]) {
      final raw = map[key];
      if (raw is! List) continue;
      for (final item in raw) {
        if (item is String) {
          final cleaned = decodeMetaString(item).trim();
          if (cleaned.isNotEmpty) out.add(cleaned);
        } else if (item is Map) {
          for (final field in const ['advertiser_name', 'name', 'value']) {
            final val = item[field];
            if (val is String) {
              final cleaned = decodeMetaString(val).trim();
              if (cleaned.isNotEmpty) {
                out.add(cleaned);
                break;
              }
            }
          }
        }
      }
    }

    // Handle label_values variant when filename clearly indicates advertisers.
    if (lowerFileName.contains('advertiser') ||
        lowerFileName.contains('custom_audience')) {
      final labelValues = map['label_values'];
      if (labelValues is List) {
        _extractFromLabelValues(labelValues, out);
      }
    }

    return out.length > before;
  }

  @override
  GoogleTakeoutSummary parseGoogleJsonMap(
    Map<String, String> fileNameToContent,
  ) {
    var totalActivityRecords = 0;
    final keywordCounts = <String, int>{};
    final highIntentSignals = <String>{};
    final activeHourHistogram = <int, int>{};
    var locationPointCount = 0;
    final visitedPlaceKeys = <String>{};
    final parsedFiles = <String>[];

    for (final entry in fileNameToContent.entries) {
      final fileName = entry.key;
      final content = _stripBom(entry.value).trim();
      if (content.isEmpty) continue;

      dynamic decoded;
      try {
        decoded = jsonDecode(content);
      } on FormatException {
        continue;
      }

      var contributed = false;

      if (decoded is List) {
        final activityDelta = _parseGoogleActivityList(
          decoded,
          keywordCounts: keywordCounts,
          highIntentSignals: highIntentSignals,
          activeHourHistogram: activeHourHistogram,
        );
        if (activityDelta > 0) {
          totalActivityRecords += activityDelta;
          contributed = true;
        }
      } else if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);

        // 1. Legacy Records.json: { "locations": [...] }
        final locations = map['locations'];
        if (locations is List) {
          final delta = _parseGoogleLocationsList(locations, visitedPlaceKeys);
          if (delta > 0) {
            locationPointCount += delta;
            contributed = true;
          }
        }

        // 2. Semantic Location History: { "timelineObjects": [...] }
        final timelineObjects = map['timelineObjects'];
        if (timelineObjects is List) {
          final delta = _parseSemanticTimelineObjects(
            timelineObjects,
            visitedPlaceKeys,
          );
          if (delta > 0) {
            locationPointCount += delta;
            contributed = true;
          }
        }

        // 3. Newer Timeline.json: { "semanticSegments": [...], "rawSignals": [...] }
        final semanticSegments = map['semanticSegments'];
        if (semanticSegments is List) {
          final delta = _parseTimelineSemanticSegments(
            semanticSegments,
            visitedPlaceKeys,
          );
          if (delta > 0) {
            locationPointCount += delta;
            contributed = true;
          }
        }

        final rawSignals = map['rawSignals'];
        if (rawSignals is List) {
          final delta = _parseTimelineRawSignals(rawSignals, visitedPlaceKeys);
          if (delta > 0) {
            locationPointCount += delta;
            contributed = true;
          }
        }
      }

      if (contributed) {
        parsedFiles.add(fileName);
      }
    }

    final sortedKeywords = keywordCounts.entries.toList()
      ..sort((a, b) {
        final cntCmp = b.value.compareTo(a.value);
        if (cntCmp != 0) return cntCmp;
        return a.key.compareTo(b.key);
      });

    final topKeywords = <String, int>{
      for (final e in sortedKeywords.take(_maxTopKeywords)) e.key: e.value,
    };

    final sortedHours = Map<int, int>.fromEntries(
      activeHourHistogram.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key)),
    );

    return GoogleTakeoutSummary(
      totalActivityRecords: totalActivityRecords,
      topSearchKeywords: topKeywords,
      shoppingAndTravelSignals:
          highIntentSignals.take(_maxHighIntentSignals).toList(),
      activeHourHistogram: sortedHours,
      locationPointCount: locationPointCount,
      estimatedUniquePlaces: visitedPlaceKeys.length,
      parsedFiles: parsedFiles,
      parsedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  int _parseGoogleActivityList(
    List<dynamic> records, {
    required Map<String, int> keywordCounts,
    required Set<String> highIntentSignals,
    required Map<int, int> activeHourHistogram,
  }) {
    var parsedCount = 0;

    for (final item in records) {
      if (item is! Map) continue;
      final title = (item['title'] as String?)?.trim();
      final timeRaw = item['time'];
      final hasActivityShape =
          title != null &&
          title.isNotEmpty &&
          (timeRaw != null ||
              item.containsKey('products') ||
              item.containsKey('titleUrl') ||
              item.containsKey('header'));
      if (!hasActivityShape) continue;

      parsedCount += 1;

      final hour = _extractHourOfDay(timeRaw);
      if (hour != null && hour >= 0 && hour <= 23) {
        activeHourHistogram[hour] = (activeHourHistogram[hour] ?? 0) + 1;
      }

      final searchQuery = _extractSearchQuery(title);
      if (searchQuery != null && searchQuery.isNotEmpty) {
        for (final token in _tokenizeQuery(searchQuery)) {
          keywordCounts[token] = (keywordCounts[token] ?? 0) + 1;
        }
      }

      final titleUrl = (item['titleUrl'] as String?) ?? '';
      final signal = _detectHighIntentSignal(
        searchQuery ?? _stripCommonActivityPrefix(title),
        titleUrl,
      );
      if (signal != null && highIntentSignals.length < _maxHighIntentSignals) {
        highIntentSignals.add(signal);
      }
    }

    return parsedCount;
  }

  static String? _extractSearchQuery(String title) {
    final lower = title.toLowerCase();
    if (lower.startsWith('searched for ')) {
      return _stripQuotes(title.substring('searched for '.length).trim());
    }
    if (title.startsWith('搜尋了 ')) {
      return _stripQuotes(title.substring('搜尋了 '.length).trim());
    }
    if (title.startsWith('搜尋了「') && title.endsWith('」')) {
      return title.substring(4, title.length - 1).trim();
    }
    if (title.startsWith('搜尋了')) {
      return _stripQuotes(title.substring(3).trim());
    }
    return null;
  }

  static String _stripCommonActivityPrefix(String title) {
    final prefixes = [
      'Visited ',
      'Watched ',
      'Used ',
      '造訪了 ',
      '觀看了 ',
      '使用了 ',
    ];
    for (final prefix in prefixes) {
      if (title.startsWith(prefix)) {
        return _stripQuotes(title.substring(prefix.length).trim());
      }
    }
    return _stripQuotes(title.trim());
  }

  static String _stripQuotes(String s) {
    var result = s.trim();
    const pairs = [
      ('"', '"'),
      ("'", "'"),
      ('「', '」'),
      ('『', '』'),
    ];
    for (final (open, close) in pairs) {
      if (result.length >= 2 &&
          result.startsWith(open) &&
          result.endsWith(close)) {
        result = result.substring(1, result.length - 1).trim();
      }
    }
    return result;
  }

  static final RegExp _tokenSplitRegex = RegExp(
    r'''[\s,、/\\|?!()\[\]{}「」『』：:;'"·•—–]+''',
  );

  static const Set<String> _stopWords = {
    'a',
    'an',
    'the',
    'to',
    'in',
    'on',
    'at',
    'of',
    'for',
    'and',
    'or',
    'with',
    'from',
    'by',
    'is',
    'are',
    'how',
    'what',
    'where',
    'best',
    'vs',
    '的',
    '了',
    '在',
    '是',
    '和',
    '與',
    '嗎',
    '推薦',
  };

  static List<String> _tokenizeQuery(String query) {
    final parts = query.split(_tokenSplitRegex);
    final tokens = <String>[];
    for (final raw in parts) {
      final token = raw.trim().toLowerCase();
      if (token.length < 2) continue;
      if (_stopWords.contains(token)) continue;
      tokens.add(token);
    }
    if (tokens.isEmpty) {
      final fallback = query.trim().toLowerCase();
      if (fallback.isNotEmpty) {
        return [fallback];
      }
    }
    return tokens;
  }

  static const List<(String, List<String>)> _highIntentCategories = [
    (
      '旅遊',
      [
        '機票',
        '飯店',
        '酒店',
        '住宿',
        '訂房',
        '航空',
        '高鐵',
        '租車',
        '旅遊',
        '行程',
        'agoda',
        'booking',
        'expedia',
        'skyscanner',
        'trip.com',
        'airbnb',
        'klook',
        'kkday',
        'uber',
        'grab',
        'flight',
        'hotel',
        'airline',
        'resort',
        'airport',
      ],
    ),
    (
      '購物',
      [
        '蝦皮',
        'shopee',
        'momo',
        'pchome',
        '淘寶',
        'coupang',
        'amazon',
        '比價',
        '折價券',
        '優惠',
        '價格',
        '多少錢',
        '特價',
        '購物',
        '精品',
        'iphone',
        'macbook',
        'ipad',
        'dyson',
        'rolex',
        'price',
        'discount',
        'coupon',
        'buy',
        'shopping',
        'checkout',
      ],
    ),
    (
      '金融',
      [
        '信用卡',
        '貸款',
        '房貸',
        '投資',
        '股票',
        '基金',
        '保險',
        '匯率',
        '理財',
        'etf',
        'credit card',
        'loan',
        'mortgage',
        'invest',
        'stock',
        'insurance',
        'finance',
      ],
    ),
  ];

  static String? _detectHighIntentSignal(String text, String url) {
    final combined = '${text.toLowerCase()} ${url.toLowerCase()}';
    for (final (category, keywords) in _highIntentCategories) {
      for (final kw in keywords) {
        if (combined.contains(kw)) {
          final snippet =
              text.length > 48 ? '${text.substring(0, 48)}…' : text;
          return '$category：$snippet';
        }
      }
    }
    return null;
  }

  int _parseGoogleLocationsList(
    List<dynamic> locations,
    Set<String> visitedPlaceKeys,
  ) {
    var count = 0;
    for (final item in locations) {
      if (item is! Map) continue;
      count += 1;
      final latE7 = item['latitudeE7'];
      final lngE7 = item['longitudeE7'];
      if (latE7 is num && lngE7 is num) {
        visitedPlaceKeys.add(_bucketCoord(latE7 / 1e7, lngE7 / 1e7));
      } else {
        final lat = item['latitude'];
        final lng = item['longitude'];
        if (lat is num && lng is num) {
          visitedPlaceKeys.add(_bucketCoord(lat.toDouble(), lng.toDouble()));
        }
      }
    }
    return count;
  }

  int _parseSemanticTimelineObjects(
    List<dynamic> timelineObjects,
    Set<String> visitedPlaceKeys,
  ) {
    var count = 0;
    for (final obj in timelineObjects) {
      if (obj is! Map) continue;

      final placeVisit = obj['placeVisit'];
      if (placeVisit is Map) {
        count += 1;
        final location = placeVisit['location'];
        if (location is Map) {
          final placeId = (location['placeId'] as String?)?.trim();
          final name = (location['name'] as String?)?.trim();
          if (placeId != null && placeId.isNotEmpty) {
            visitedPlaceKeys.add('pid:$placeId');
          } else if (name != null && name.isNotEmpty) {
            visitedPlaceKeys.add('name:$name');
          } else {
            final latE7 = location['latitudeE7'];
            final lngE7 = location['longitudeE7'];
            if (latE7 is num && lngE7 is num) {
              visitedPlaceKeys.add(_bucketCoord(latE7 / 1e7, lngE7 / 1e7));
            }
          }
        }
      }

      final activitySegment = obj['activitySegment'];
      if (activitySegment is Map) {
        final waypointPath = activitySegment['waypointPath'];
        final waypoints =
            waypointPath is Map ? waypointPath['waypoints'] : null;
        if (waypoints is List && waypoints.isNotEmpty) {
          count += waypoints.length;
        } else {
          count += 1;
        }

        for (final key in const ['startLocation', 'endLocation']) {
          final loc = activitySegment[key];
          if (loc is Map) {
            final latE7 = loc['latitudeE7'];
            final lngE7 = loc['longitudeE7'];
            if (latE7 is num && lngE7 is num) {
              visitedPlaceKeys.add(_bucketCoord(latE7 / 1e7, lngE7 / 1e7));
            }
          }
        }
      }
    }
    return count;
  }

  int _parseTimelineSemanticSegments(
    List<dynamic> segments,
    Set<String> visitedPlaceKeys,
  ) {
    var count = 0;
    for (final seg in segments) {
      if (seg is! Map) continue;

      var segmentPoints = 0;
      final timelinePath = seg['timelinePath'];
      if (timelinePath is List && timelinePath.isNotEmpty) {
        segmentPoints += timelinePath.length;
        for (final pt in timelinePath) {
          if (pt is Map && pt['point'] is String) {
            final bucket = _parseLatLngStringToBucket(pt['point'] as String);
            if (bucket != null) visitedPlaceKeys.add(bucket);
          }
        }
      }

      final visit = seg['visit'];
      if (visit is Map) {
        if (segmentPoints == 0) segmentPoints = 1;
        final topCandidate = visit['topCandidate'];
        if (topCandidate is Map) {
          final placeId = (topCandidate['placeId'] as String?)?.trim();
          if (placeId != null && placeId.isNotEmpty) {
            visitedPlaceKeys.add('pid:$placeId');
          } else {
            final placeLoc = topCandidate['placeLocation'];
            if (placeLoc is Map && placeLoc['latLng'] is String) {
              final bucket = _parseLatLngStringToBucket(
                placeLoc['latLng'] as String,
              );
              if (bucket != null) visitedPlaceKeys.add(bucket);
            }
          }
        }
      }

      final activity = seg['activity'];
      if (activity is Map) {
        if (segmentPoints == 0) segmentPoints = 1;
        for (final key in const ['start', 'end']) {
          final loc = activity[key];
          if (loc is Map && loc['latLng'] is String) {
            final bucket = _parseLatLngStringToBucket(loc['latLng'] as String);
            if (bucket != null) visitedPlaceKeys.add(bucket);
          }
        }
      }

      count += segmentPoints;
    }
    return count;
  }

  int _parseTimelineRawSignals(
    List<dynamic> signals,
    Set<String> visitedPlaceKeys,
  ) {
    var count = 0;
    for (final sig in signals) {
      if (sig is! Map) continue;
      final position = sig['position'];
      if (position is Map) {
        count += 1;
        final latLng = position['LatLng'] ?? position['latLng'];
        if (latLng is String) {
          final bucket = _parseLatLngStringToBucket(latLng);
          if (bucket != null) visitedPlaceKeys.add(bucket);
        }
      }
    }
    return count;
  }

  static final RegExp _latLngStringRegex = RegExp(
    r'(-?\d+(?:\.\d+)?)\s*°?\s*,\s*(-?\d+(?:\.\d+)?)\s*°?',
  );

  static String? _parseLatLngStringToBucket(String raw) {
    final match = _latLngStringRegex.firstMatch(raw);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) return null;
    return _bucketCoord(lat, lng);
  }

  /// Buckets coordinates to ~110m precision (3 decimal places) to estimate unique visited places.
  static String _bucketCoord(double lat, double lng) {
    final latKey = (lat * 1000).round();
    final lngKey = (lng * 1000).round();
    return 'geo:$latKey,$lngKey';
  }

  static final RegExp _isoHourWithOffsetRegex = RegExp(
    r'T(\d{2}):\d{2}(?::\d{2}(?:\.\d+)?)?(?:[+-]\d{2}:?\d{2})?$',
  );

  static int? _extractHourOfDay(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      // Preserve explicit wall-clock hour when a local offset is provided.
      if (!trimmed.endsWith('Z') && !trimmed.endsWith('z')) {
        final match = _isoHourWithOffsetRegex.firstMatch(trimmed);
        if (match != null) {
          final hour = int.tryParse(match.group(1)!);
          if (hour != null && hour >= 0 && hour <= 23) return hour;
        }
      }
      final dt = DateTime.tryParse(trimmed);
      if (dt != null) return dt.hour;
    }
    if (raw is num) {
      final ms = _parseTimestampMs(raw);
      if (ms != null) {
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).hour;
      }
    }
    return null;
  }

  static int? _parseTimestampMs(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      if (raw == 0) return 0;
      return raw.abs() >= 100000000000 ? raw.round() : (raw * 1000).round();
    }
    if (raw is String) {
      final dt = DateTime.tryParse(raw.trim());
      if (dt != null) return dt.millisecondsSinceEpoch;
      final n = num.tryParse(raw.trim());
      if (n != null) {
        return n.abs() >= 100000000000 ? n.round() : (n * 1000).round();
      }
    }
    return null;
  }

  @override
  Future<AutoParsedCloudFile> parseFileFromPath(
    String filePath,
    TrackerMatcherService matcher,
  ) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const AutoParsedCloudFile(
        detectedType: 'unknown',
        message: '找不到指定的檔案，請確認檔案路徑後重試。',
      );
    }

    final ext = p.extension(filePath).toLowerCase();
    final baseName = p.basename(filePath);

    if (ext == '.ndjson') {
      return _parseSingleNdjson(file, matcher);
    }

    if (ext == '.json') {
      final stat = await file.stat();
      if (stat.size > maxExtractFileBytes) {
        return const AutoParsedCloudFile(
          detectedType: 'unknown',
          message: 'JSON 檔案超過 30 MB 上限，為避免行動裝置記憶體不足已略過解析。',
        );
      }
      final content = await file.readAsString();
      return _autoDetectSingleJsonContent(baseName, content, matcher);
    }

    if (ext == '.zip') {
      return _parseZipArchive(filePath, matcher);
    }

    return AutoParsedCloudFile(
      detectedType: 'unknown',
      message: '不支援的檔案格式（$ext），請匯入 .ndjson、.json 或 .zip 檔案。',
    );
  }

  Future<AutoParsedCloudFile> _parseSingleNdjson(
    File file,
    TrackerMatcherService matcher,
  ) async {
    final stat = await file.stat();
    if (stat.size > maxExtractFileBytes) {
      return const AutoParsedCloudFile(
        detectedType: 'unknown',
        message: 'iOS 隱私權報告檔案超過 30 MB 上限，請匯出較短時間範圍後重試。',
      );
    }
    final content = await file.readAsString();
    final audit = iosParser.parseNdjsonString(content, matcher);
    if (audit.totalEvents > 0 || audit.iosAccessEvents.isNotEmpty) {
      return AutoParsedCloudFile(
        iosTrackerAudit: audit,
        detectedType: 'ios_ndjson',
        message: _formatIosSummaryMessage(audit),
      );
    }
    return const AutoParsedCloudFile(
      detectedType: 'unknown',
      message: '無法從此 .ndjson 檔案解析出有效的 iOS App 隱私權報告紀錄。',
    );
  }

  AutoParsedCloudFile _autoDetectSingleJsonContent(
    String fileName,
    String content,
    TrackerMatcherService matcher,
  ) {
    // 1. Check if JSON array contains iOS App Privacy Report entries.
    if (_looksLikeIosPrivacyJson(content)) {
      final audit = iosParser.parseNdjsonString(content, matcher);
      if (audit.totalEvents > 0 || audit.iosAccessEvents.isNotEmpty) {
        return AutoParsedCloudFile(
          iosTrackerAudit: audit,
          detectedType: 'ios_ndjson',
          message: _formatIosSummaryMessage(audit),
        );
      }
    }

    // 2. Try Meta export schema.
    final meta = parseMetaJsonMap({fileName: content});
    if (!meta.isEmpty) {
      return AutoParsedCloudFile(
        metaSummary: meta,
        detectedType: 'meta',
        message: _formatMetaSummaryMessage(meta),
      );
    }

    // 3. Try Google Takeout schema.
    final google = parseGoogleJsonMap({fileName: content});
    if (!google.isEmpty) {
      return AutoParsedCloudFile(
        googleSummary: google,
        detectedType: 'google',
        message: _formatGoogleSummaryMessage(google),
      );
    }

    return AutoParsedCloudFile(
      detectedType: 'unknown',
      message: '已讀取 $fileName，但未偵測到支援的 Meta、Google Takeout 或 iOS 隱私權報告結構。',
    );
  }

  Future<AutoParsedCloudFile> _parseZipArchive(
    String filePath,
    TrackerMatcherService matcher,
  ) async {
    final relevantJsonMap = <String, String>{};
    final fallbackJsonMap = <String, String>{};
    final ndjsonParts = <String>[];
    var skippedLargeCount = 0;

    final inputStream = InputFileStream(filePath);
    try {
      final archive = ZipDecoder().decodeStream(inputStream);

      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final normalizedName = entry.name.replaceAll('\\', '/');
        final lowerName = normalizedName.toLowerCase();

        // Ignore macOS metadata artifacts inside zips.
        if (lowerName.startsWith('__macosx/') ||
            p.basename(lowerName).startsWith('._')) {
          continue;
        }

        final isNdjson = lowerName.endsWith('.ndjson');
        final isJson = lowerName.endsWith('.json');
        if (!isNdjson && !isJson) continue;

        if (entry.size > maxExtractFileBytes) {
          skippedLargeCount += 1;
          continue;
        }

        if (isNdjson) {
          final bytes = entry.readBytes();
          if (bytes != null) {
            ndjsonParts.add(utf8.decode(bytes, allowMalformed: true));
          }
          continue;
        }

        if (_isRelevantZipJsonPath(lowerName)) {
          final bytes = entry.readBytes();
          if (bytes != null) {
            relevantJsonMap[normalizedName] =
                utf8.decode(bytes, allowMalformed: true);
          }
        } else if (fallbackJsonMap.length < _maxFallbackSmallZipFiles &&
            entry.size <= _maxFallbackSmallZipJsonBytes) {
          final bytes = entry.readBytes();
          if (bytes != null) {
            fallbackJsonMap[normalizedName] =
                utf8.decode(bytes, allowMalformed: true);
          }
        }
      }
    } catch (_) {
      return const AutoParsedCloudFile(
        detectedType: 'unknown',
        message: '無法解壓縮此 ZIP 檔案，檔案可能已損毀或受密碼保護。',
      );
    } finally {
      await inputStream.close();
    }

    if (ndjsonParts.isNotEmpty) {
      final combined = ndjsonParts.join('\n');
      final audit = iosParser.parseNdjsonString(combined, matcher);
      if (audit.totalEvents > 0 || audit.iosAccessEvents.isNotEmpty) {
        return AutoParsedCloudFile(
          iosTrackerAudit: audit,
          detectedType: 'ios_ndjson',
          message: _formatIosSummaryMessage(audit),
        );
      }
    }

    final candidateMap =
        relevantJsonMap.isNotEmpty ? relevantJsonMap : fallbackJsonMap;

    if (candidateMap.isEmpty) {
      final suffix = skippedLargeCount > 0
          ? '（另有 $skippedLargeCount 個超過 30 MB 的大型 JSON 檔已略過）'
          : '';
      return AutoParsedCloudFile(
        detectedType: 'unknown',
        message: '壓縮檔中未找到支援的 Meta、Google Takeout 或 iOS 隱私權報告 JSON 檔案$suffix。',
      );
    }

    final meta = parseMetaJsonMap(candidateMap);
    final google = parseGoogleJsonMap(candidateMap);

    if (!meta.isEmpty && !google.isEmpty) {
      final metaWeight = meta.adInterests.length +
          meta.offMetaCompanies.length +
          meta.customAudienceAdvertisers.length;
      final googleWeight =
          google.totalActivityRecords + google.locationPointCount;
      final primaryType = metaWeight >= googleWeight ? 'meta' : 'google';
      return AutoParsedCloudFile(
        metaSummary: meta,
        googleSummary: google,
        detectedType: primaryType,
        message:
            '已從壓縮檔同時解析 Meta 與 Google 資料：${_formatMetaSummaryMessage(meta)} ${_formatGoogleSummaryMessage(google)}',
      );
    }

    if (!meta.isEmpty) {
      return AutoParsedCloudFile(
        metaSummary: meta,
        detectedType: 'meta',
        message: _formatMetaSummaryMessage(meta),
      );
    }

    if (!google.isEmpty) {
      return AutoParsedCloudFile(
        googleSummary: google,
        detectedType: 'google',
        message: _formatGoogleSummaryMessage(google),
      );
    }

    // Fallback check for iOS privacy report JSON array inside zip.
    for (final content in candidateMap.values) {
      if (_looksLikeIosPrivacyJson(content)) {
        final audit = iosParser.parseNdjsonString(content, matcher);
        if (audit.totalEvents > 0 || audit.iosAccessEvents.isNotEmpty) {
          return AutoParsedCloudFile(
            iosTrackerAudit: audit,
            detectedType: 'ios_ndjson',
            message: _formatIosSummaryMessage(audit),
          );
        }
      }
    }

    return const AutoParsedCloudFile(
      detectedType: 'unknown',
      message: '已解壓縮檔案，但其中的 JSON 不符合 Meta、Google Takeout 或 iOS 隱私權報告格式。',
    );
  }

  static bool _isRelevantZipJsonPath(String lowerPath) {
    const patterns = [
      'ads_interests',
      'ad_interests',
      'your_topics',
      'off_facebook_activity',
      'your_activity_off_meta',
      'apps_and_websites_off_of_facebook',
      'advertisers_using_your_activity',
      'custom_audiences',
      'myactivity',
      'my activity',
      'records.json',
      'timeline.json',
      'semantic location history',
      'location history',
      'app_privacy_report',
    ];
    for (final pattern in patterns) {
      if (lowerPath.contains(pattern)) return true;
    }
    return false;
  }

  static bool _looksLikeIosPrivacyJson(String content) {
    return content.contains('"networkActivity"') ||
        (content.contains('"bundleID"') && content.contains('"domain"')) ||
        (content.contains('"accessor"') && content.contains('"category"'));
  }

  static String _formatIosSummaryMessage(TrackerAuditResult audit) {
    return '已解析 iOS App 隱私權報告：共 ${audit.totalEvents} 筆網路連線紀錄'
        '（其中 ${audit.trackerEvents} 筆命中追蹤器，涵蓋 ${audit.topEntities.length} 家追蹤企業），'
        '另有 ${audit.iosAccessEvents.length} 筆感測器存取紀錄。';
  }

  static String _formatMetaSummaryMessage(MetaExportSummary meta) {
    return '已解析 Meta 匯出資料（${meta.parsedFiles.length} 個檔案）：'
        '發現 ${meta.adInterests.length} 項廣告興趣標籤、'
        '${meta.offMetaCompanies.length} 家站外追蹤企業'
        '（共 ${meta.totalOffMetaEvents} 筆站外事件）、'
        '${meta.customAudienceAdvertisers.length} 家自訂受眾廣告商。';
  }

  static String _formatGoogleSummaryMessage(GoogleTakeoutSummary google) {
    return '已解析 Google Takeout 資料（${google.parsedFiles.length} 個檔案）：'
        '共 ${google.totalActivityRecords} 筆活動紀錄、'
        '${google.shoppingAndTravelSignals.length} 筆高商業意圖訊號、'
        '${google.locationPointCount} 筆定位紀錄'
        '（估計造訪 ${google.estimatedUniquePlaces} 個地點）。';
  }

  static String _stripBom(String content) {
    if (content.startsWith('\uFEFF')) {
      return content.substring(1);
    }
    return content;
  }
}

class _OffMetaAccumulator {
  _OffMetaAccumulator(this.companyName);

  final String companyName;
  int eventCount = 0;
  final Set<String> eventTypes = {};
  int? lastEventTimestampMs;

  OffMetaCompanyEvent build() {
    return OffMetaCompanyEvent(
      companyName: companyName,
      eventCount: eventCount,
      eventTypes: eventTypes.toList(),
      lastEventTimestampMs: lastEventTimestampMs,
    );
  }
}
