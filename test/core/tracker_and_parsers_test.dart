import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:know_my_price/core/db/local_database.dart';
import 'package:know_my_price/core/models/models.dart';
import 'package:know_my_price/core/parsers/cloud_export_parser.dart';
import 'package:know_my_price/core/parsers/ios_privacy_report_parser.dart';
import 'package:know_my_price/core/tracker/tracker_matcher.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this._assets);

  final Map<String, String> _assets;

  @override
  Future<ByteData> load(String key) async {
    final value = _assets[key];
    if (value == null) {
      throw Exception('Asset not found: $key');
    }
    final bytes = Uint8List.fromList(utf8.encode(value));
    return ByteData.sublistView(bytes);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final value = _assets[key];
    if (value == null) {
      throw Exception('Asset not found: $key');
    }
    return value;
  }
}

void main() {
  late String compactRadarJson;
  late CompactTrackerMatcher matcher;

  setUpAll(() {
    sqfliteFfiInit();
    compactRadarJson =
        File('assets/tracker_radar_compact.json').readAsStringSync();
    matcher = CompactTrackerMatcher.fromJsonString(compactRadarJson);
  });

  group('CompactTrackerMatcher', () {
    test('loads real compact tracker dataset from JSON string and AssetBundle',
        () async {
      expect(matcher.isLoaded, isTrue);
      expect(matcher.domainCount, greaterThanOrEqualTo(90));

      final bundleMatcher = CompactTrackerMatcher(
        assetBundle: _FakeAssetBundle({
          CompactTrackerMatcher.defaultAssetPath: compactRadarJson,
        }),
      );
      expect(bundleMatcher.isLoaded, isFalse);
      await bundleMatcher.ensureLoaded();
      expect(bundleMatcher.isLoaded, isTrue);
      expect(bundleMatcher.domainCount, matcher.domainCount);
    });

    test('matches exact domains, deep subdomains, uppercase, and trailing dots',
        () {
      final exact = matcher.matchDomain('doubleclick.net');
      expect(exact, isNotNull);
      expect(exact!.entity, 'Google LLC');
      expect(exact.matchedDomain, 'doubleclick.net');

      final sub = matcher.matchDomain('  A.B.C.DoubleClick.NET.  ');
      expect(sub, isNotNull);
      expect(sub!.matchedDomain, 'doubleclick.net');
      expect(sub.entity, 'Google LLC');

      final appsFlyer = matcher.matchDomain('gcdsdk.appsflyersdk.com.');
      expect(appsFlyer, isNotNull);
      expect(appsFlyer!.entity, 'AppsFlyer Ltd.');
      expect(appsFlyer.fingerprintingScore, 3);

      expect(matcher.matchDomain('example.org'), isNull);
      expect(matcher.matchDomain(''), isNull);
      expect(matcher.matchDomain('...'), isNull);
    });

    test('summarizes Android DNS events with entity rankings and app breakdowns',
        () {
      final events = [
        const DnsQueryEvent(
          domain: 'a.b.doubleclick.net.',
          queryType: 'A',
          timestampMs: 1700000001000,
          foregroundAppHint: 'com.shopee.tw',
        ),
        const DnsQueryEvent(
          domain: 'crashlyticsreports-pa.googleapis.com',
          queryType: 'AAAA',
          timestampMs: 1700000002000,
          foregroundAppHint: 'com.shopee.tw',
        ),
        const DnsQueryEvent(
          domain: 'www.google-analytics.com',
          queryType: 'A',
          timestampMs: 1700000003000,
          foregroundAppHint: 'com.ubercab',
        ),
        const DnsQueryEvent(
          domain: 'graph.facebook.com',
          queryType: 'A',
          timestampMs: 1700000004000,
          foregroundAppHint: 'com.shopee.tw',
        ),
        const DnsQueryEvent(
          domain: 'cdn.appsflyersdk.com',
          queryType: 'A',
          timestampMs: 1700000005000,
          foregroundAppHint: 'com.shopee.tw',
        ),
        const DnsQueryEvent(
          domain: 'api.example.com',
          queryType: 'A',
          timestampMs: 1700000006000,
          foregroundAppHint: 'com.shopee.tw',
        ),
        const DnsQueryEvent(
          domain: 'static.wikipedia.org',
          queryType: 'A',
          timestampMs: 1700000007000,
        ),
      ];

      final result = matcher.summarizeDnsEvents(events);
      expect(result.sourceLabel, 'Android DNS 即時監控');
      expect(result.totalEvents, 7);
      expect(result.trackerEvents, 5);
      expect(result.uniqueTrackerDomains, 5);
      expect(result.recentDnsEvents.length, 7);
      expect(result.recentDnsEvents.first.isTracker, isTrue);
      expect(result.recentDnsEvents.last.isTracker, isFalse);

      // Google LLC has 3 hits across 3 unique domains and highest rank pricingRelevance ("高：...")
      expect(result.topEntities.first.entity, 'Google LLC');
      expect(result.topEntities.first.totalHits, 3);
      expect(result.topEntities.first.uniqueDomains, 3);
      expect(result.topEntities.first.maxFingerprintingScore, 2);
      expect(result.topEntities.first.pricingRelevance.startsWith('高'), isTrue);
      expect(
        result.topEntities.first.associatedApps,
        containsAll(['com.shopee.tw', 'com.ubercab']),
      );

      // App breakdowns exclude null foregroundAppHint
      expect(result.appBreakdowns.length, 2);
      final shopee = result.appBreakdowns.first;
      expect(shopee.appIdentifier, 'com.shopee.tw');
      expect(shopee.totalNetworkHits, 5);
      expect(shopee.trackerHits, 4);
      expect(
        shopee.trackerEntities,
        containsAll(['AppsFlyer Ltd.', 'Google LLC', 'Meta Platforms, Inc.']),
      );
    });
  });

  group('SqfliteLocalDatabase', () {
    late SqfliteLocalDatabase db;

    setUp(() async {
      db = SqfliteLocalDatabase(
        databasePath: inMemoryDatabasePath,
        databaseFactory: databaseFactoryFfi,
        maxRows: 5,
      );
      await db.init();
    });

    tearDown(() async {
      await db.close();
    });

    test('inserts, queries in reverse timestamp order, counts, and clears',
        () async {
      await db.insertDnsEvent(
        const DnsQueryEvent(
          domain: 'First.DoubleClick.Net',
          queryType: 'A',
          timestampMs: 1000,
          foregroundAppHint: 'com.app.a',
        ),
      );
      await db.insertDnsEvents(const [
        DnsQueryEvent(
          domain: 'second.criteo.com',
          queryType: 'AAAA',
          timestampMs: 3000,
          foregroundAppHint: 'com.app.b',
        ),
        DnsQueryEvent(
          domain: 'third.appsflyer.com',
          queryType: 'A',
          timestampMs: 2000,
        ),
      ]);

      expect(await db.getDnsEventCount(), 3);

      final recent = await db.getRecentDnsEvents(limit: 2);
      expect(recent.length, 2);
      expect(recent[0].domain, 'second.criteo.com');
      expect(recent[0].timestampMs, 3000);
      expect(recent[0].foregroundAppHint, 'com.app.b');
      expect(recent[1].domain, 'third.appsflyer.com');
      expect(recent[1].timestampMs, 2000);

      await db.clearDnsEvents();
      expect(await db.getDnsEventCount(), 0);
      expect(await db.getRecentDnsEvents(), isEmpty);
    });

    test('prunes oldest rows gracefully when exceeding maxRows', () async {
      final batch = List.generate(
        8,
        (i) => DnsQueryEvent(
          domain: 'd$i.doubleclick.net',
          queryType: 'A',
          timestampMs: 1000 + i * 100,
        ),
      );
      await db.insertDnsEvents(batch);

      expect(await db.getDnsEventCount(), 5);
      final remaining = await db.getRecentDnsEvents(limit: 10);
      expect(
        remaining.map((e) => e.domain).toList(),
        [
          'd7.doubleclick.net',
          'd6.doubleclick.net',
          'd5.doubleclick.net',
          'd4.doubleclick.net',
          'd3.doubleclick.net',
        ],
      );
    });
  });

  group('DefaultIosPrivacyReportParser', () {
    const parser = DefaultIosPrivacyReportParser();

    test('parses real NDJSON lines, skips malformed lines, and combines sensors',
        () {
      const sampleNdjson = '''

{"type":"networkActivity","bundleID":"com.ubercab.UberClient","domain":"api.appsflyer.com","hits":12,"firstTimeStamp":"2026-12-19T10:00:00+08:00","lastTimeStamp":"2026-12-19T11:00:00+08:00","context":"app"}
NOT A VALID JSON LINE
{"type":"networkActivity","accessor":{"identifier":"com.agoda.mobile"},"domain":"ad.doubleclick.net.","timeStamp":1734570000,"context":"app"}
{"type":"networkActivity","bundleID":"com.agoda.mobile","domain":"api.agoda.com","hits":5,"timeStamp":1734570050000}
{"type":"access","accessor":{"identifier":"com.ubercab.UberClient"},"category":"location","timeStamp":"2026-12-19T10:05:00Z","kind":"intervalBegin"}
{"type":"access","accessor":{"identifier":"com.ubercab.UberClient"},"category":"location","timeStamp":"2026-12-19T10:15:00Z","kind":"intervalEnd"}
{"type":"access","bundleID":"com.instagram.ios","category":"camera","timeStamp":"2026-12-19T10:20:00Z","kind":"event"}
''';

      final audit = parser.parseNdjsonString(sampleNdjson, matcher);
      expect(audit.sourceLabel, 'iOS App 隱私權報告 (.ndjson)');
      expect(audit.totalEvents, 18); // 12 + 1 (default) + 5
      expect(audit.trackerEvents, 13); // 12 (appsflyer) + 1 (doubleclick)
      expect(audit.uniqueTrackerDomains, 2);
      expect(audit.iosAccessEvents.length, 3);

      expect(audit.topEntities.first.entity, 'AppsFlyer Ltd.');
      expect(audit.topEntities.first.totalHits, 12);
      expect(
        audit.topEntities.first.associatedApps,
        ['com.ubercab.UberClient'],
      );

      final uber = audit.appBreakdowns.firstWhere(
        (b) => b.appIdentifier == 'com.ubercab.UberClient',
      );
      expect(uber.trackerHits, 12);
      expect(uber.sensorAccessCounts['location'], 2);

      final ig = audit.appBreakdowns.firstWhere(
        (b) => b.appIdentifier == 'com.instagram.ios',
      );
      expect(ig.totalNetworkHits, 0);
      expect(ig.sensorAccessCounts['camera'], 1);
    });

    test('tolerates JSON array wrapper converted from NDJSON', () {
      final jsonArray = jsonEncode([
        {
          'type': 'networkActivity',
          'bundleID': 'com.shop.app',
          'domain': 'static.criteo.net',
          'hits': 4,
          'timeStamp': '2026-12-19T08:00:00Z',
        },
        {
          'type': 'access',
          'accessor': {'identifier': 'com.shop.app'},
          'category': 'photos',
          'timeStamp': '2026-12-19T08:01:00Z',
          'kind': 'event',
        },
      ]);

      final audit = parser.parseNdjsonString(jsonArray, matcher);
      expect(audit.totalEvents, 4);
      expect(audit.trackerEvents, 4);
      expect(audit.topEntities.single.entity, 'Criteo S.A.');
      expect(audit.iosAccessEvents.single.category, 'photos');
    });
  });

  group('DefaultCloudExportParser', () {
    const parser = DefaultCloudExportParser();

    test('safely fixes Meta UTF-8-as-Latin1 mojibake without corrupting valid text',
        () {
      // UTF-8 bytes of "台北旅遊" interpreted as Latin-1 code units.
      final mojibake = String.fromCharCodes(utf8.encode('台北旅遊'));
      expect(mojibake, isNot('台北旅遊'));
      expect(DefaultCloudExportParser.decodeMetaString(mojibake), '台北旅遊');

      // Already-valid Chinese must remain untouched.
      expect(DefaultCloudExportParser.decodeMetaString('台北旅遊'), '台北旅遊');
      // Pure ASCII untouched.
      expect(DefaultCloudExportParser.decodeMetaString('iPhone 16 Pro'),
          'iPhone 16 Pro');
      // Real Latin-1 word (invalid as UTF-8) untouched.
      expect(DefaultCloudExportParser.decodeMetaString('Café'), 'Café');
    });

    test('parses Meta interests, off-Meta activity, and custom audience advertisers',
        () {
      final mojibakeShopee = String.fromCharCodes(utf8.encode('蝦皮購物'));
      final mojibakeInterest = String.fromCharCodes(utf8.encode('奢華旅遊'));

      final files = {
        'ads_information/ads_interests.json': jsonEncode({
          'topics_v2': [mojibakeInterest, 'iPhone'],
          'label_values': [
            {
              'label': 'Ad Interests',
              'vec': [
                {'value': '商務艙'},
              ],
            },
          ],
        }),
        'apps_and_websites_off_of_facebook/your_activity_off_meta_technologies.json':
            jsonEncode({
          'off_facebook_activity_v2': [
            {
              'name': mojibakeShopee,
              'events': [
                {'type': 'PURCHASE', 'timestamp': 1734570000},
                {'type': 'ADD_TO_CART', 'timestamp': 1734560000},
              ],
            },
            {
              'name': 'Agoda',
              'events': [
                {'type': 'VIEW_CONTENT', 'timestamp': 1734550000},
              ],
            },
          ],
        }),
        'ads_information/advertisers_using_your_activity_or_information.json':
            jsonEncode({
          'custom_audiences_all_types_v2': [
            {'advertiser_name': 'Starlux Airlines'},
            {'advertiser_name': mojibakeShopee},
          ],
        }),
      };

      final summary = parser.parseMetaJsonMap(files);
      expect(summary.isEmpty, isFalse);
      expect(summary.parsedFiles.length, 3);
      expect(summary.adInterests, containsAll(['奢華旅遊', 'iPhone', '商務艙']));
      expect(summary.totalOffMetaEvents, 3);
      expect(summary.offMetaCompanies.first.companyName, '蝦皮購物');
      expect(summary.offMetaCompanies.first.eventCount, 2);
      expect(
        summary.offMetaCompanies.first.eventTypes,
        containsAll(['PURCHASE', 'ADD_TO_CART']),
      );
      expect(
        summary.offMetaCompanies.first.lastEventTimestampMs,
        1734570000 * 1000,
      );
      expect(
        summary.customAudienceAdvertisers,
        containsAll(['Starlux Airlines', '蝦皮購物']),
      );
    });

    test('parses Google MyActivity and all 3 Location History formats', () {
      final files = {
        'Takeout/My Activity/Search/MyActivity.json': jsonEncode([
          {
            'header': 'Search',
            'title': 'Searched for 東京 機票',
            'time': '2026-12-19T23:15:00+08:00',
            'products': ['Search'],
          },
          {
            'header': 'Search',
            'title': '搜尋了 台北 飯店 Agoda',
            'time': '2026-12-19T23:45:00+08:00',
            'products': ['Search'],
          },
          {
            'header': 'Search',
            'title': 'Searched for iPhone 16 價格',
            'time': '2026-12-19T09:10:00Z',
            'products': ['Search'],
          },
          {
            'header': 'Search',
            'title': '搜尋了 信用卡 現金回饋 投資',
            'time': '2026-12-19T14:00:00Z',
            'products': ['Search'],
          },
        ]),
        'Takeout/Location History/Records.json': jsonEncode({
          'locations': [
            {'latitudeE7': 250339640, 'longitudeE7': 1215644680},
            {'latitudeE7': 250339645, 'longitudeE7': 1215644685}, // same ~110m cell
            {'latitudeE7': 250477600, 'longitudeE7': 1215170500},
          ],
        }),
        'Takeout/Location History/Semantic Location History/2026/2026_DECEMBER.json':
            jsonEncode({
          'timelineObjects': [
            {
              'placeVisit': {
                'location': {
                  'placeId': 'ChIJ_Taipei101',
                  'name': 'Taipei 101',
                },
              },
            },
          ],
        }),
        'Timeline.json': jsonEncode({
          'semanticSegments': [
            {
              'visit': {
                'topCandidate': {
                  'placeId': 'ChIJ_TaoyuanAirport',
                  'placeLocation': {'latLng': '25.0797°, 121.2342°'},
                },
              },
            },
          ],
        }),
      };

      final summary = parser.parseGoogleJsonMap(files);
      expect(summary.isEmpty, isFalse);
      expect(summary.parsedFiles.length, 4);
      expect(summary.totalActivityRecords, 4);
      expect(summary.topSearchKeywords.keys, containsAll(['機票', '飯店', 'iphone']));
      expect(summary.activeHourHistogram[23], 2);
      expect(summary.activeHourHistogram[9], 1);
      expect(summary.activeHourHistogram[14], 1);
      expect(summary.shoppingAndTravelSignals.length, greaterThanOrEqualTo(4));
      expect(
        summary.shoppingAndTravelSignals.any((s) => s.contains('機票')),
        isTrue,
      );
      expect(
        summary.shoppingAndTravelSignals.any((s) => s.contains('信用卡')),
        isTrue,
      );
      expect(summary.locationPointCount, 5); // 3 + 1 + 1
      expect(summary.estimatedUniquePlaces, 4); // 2 geo cells + 2 placeIds
    });

    test('auto-detects .ndjson, .json, and .zip files from disk', () async {
      final tempDir = await Directory.systemTemp.createTemp('kmp_parser_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      // 1. iOS .ndjson file
      final ndjsonPath = p.join(tempDir.path, 'App_Privacy_Report.ndjson');
      await File(ndjsonPath).writeAsString(
        '{"type":"networkActivity","bundleID":"com.demo.app","domain":"api.appsflyer.com","hits":3,"timeStamp":"2026-12-19T12:00:00Z"}\n',
      );
      final iosResult = await parser.parseFileFromPath(ndjsonPath, matcher);
      expect(iosResult.detectedType, 'ios_ndjson');
      expect(iosResult.iosTrackerAudit?.trackerEvents, 3);
      expect(iosResult.message, contains('iOS'));

      // 2. Meta .zip file
      final metaArchive = Archive()
        ..addFile(
          ArchiveFile.string(
            'ads_information/ads_interests.json',
            jsonEncode({'topics': ['商務旅行', '精品手錶']}),
          ),
        )
        ..addFile(
          ArchiveFile.string(
            'unrelated/readme.txt',
            'ignored non-json entry',
          ),
        );
      final metaZipPath = p.join(tempDir.path, 'facebook_export.zip');
      await File(metaZipPath)
          .writeAsBytes(ZipEncoder().encode(metaArchive));

      final metaZipResult =
          await parser.parseFileFromPath(metaZipPath, matcher);
      expect(metaZipResult.detectedType, 'meta');
      expect(metaZipResult.metaSummary?.adInterests, ['商務旅行', '精品手錶']);
      expect(metaZipResult.message, contains('Meta'));

      // 3. Google Takeout .zip file
      final googleArchive = Archive()
        ..addFile(
          ArchiveFile.string(
            'Takeout/My Activity/Search/MyActivity.json',
            jsonEncode([
              {
                'title': 'Searched for 飛往東京 機票',
                'time': '2026-12-19T22:00:00Z',
              },
            ]),
          ),
        );
      final googleZipPath = p.join(tempDir.path, 'takeout.zip');
      await File(googleZipPath)
          .writeAsBytes(ZipEncoder().encode(googleArchive));

      final googleZipResult =
          await parser.parseFileFromPath(googleZipPath, matcher);
      expect(googleZipResult.detectedType, 'google');
      expect(googleZipResult.googleSummary?.totalActivityRecords, 1);
      expect(googleZipResult.message, contains('Google'));

      // 4. Unknown JSON file
      final unknownPath = p.join(tempDir.path, 'random.json');
      await File(unknownPath).writeAsString(jsonEncode({'hello': 'world'}));
      final unknownResult =
          await parser.parseFileFromPath(unknownPath, matcher);
      expect(unknownResult.detectedType, 'unknown');

      // 5. Missing file
      final missingResult = await parser.parseFileFromPath(
        p.join(tempDir.path, 'does_not_exist.zip'),
        matcher,
      );
      expect(missingResult.detectedType, 'unknown');
    });
  });
}
