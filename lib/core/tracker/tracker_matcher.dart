import 'dart:convert';

import 'package:flutter/services.dart';

import '../contracts/service_contracts.dart';
import '../models/models.dart';

/// Matches queried domains against the bundled compact Tracker Radar dataset
/// and aggregates Android DNS events or iOS App Privacy Report records.
class CompactTrackerMatcher implements TrackerMatcherService {
  CompactTrackerMatcher({
    this.assetBundle,
    this.assetPath = defaultAssetPath,
  });

  /// Synchronous factory for pure unit tests and pre-loaded JSON strings.
  factory CompactTrackerMatcher.fromJsonString(String jsonStr) {
    final matcher = CompactTrackerMatcher();
    matcher._loadFromJsonString(jsonStr);
    return matcher;
  }

  static const String defaultAssetPath = 'assets/tracker_radar_compact.json';
  static const String androidSourceLabel = 'Android DNS 即時監控';
  static const String iosSourceLabel = 'iOS App 隱私權報告 (.ndjson)';

  final AssetBundle? assetBundle;
  final String assetPath;

  final Map<String, TrackerEntityInfo> _domains = {};
  bool _isLoaded = false;
  Future<void>? _pendingLoad;

  @override
  bool get isLoaded => _isLoaded;

  @override
  int get domainCount => _domains.length;

  @override
  Future<void> ensureLoaded() async {
    if (_isLoaded) return;
    _pendingLoad ??= _loadFromBundle();
    try {
      await _pendingLoad;
    } finally {
      _pendingLoad = null;
    }
  }

  Future<void> _loadFromBundle() async {
    final bundle = assetBundle ?? rootBundle;
    final raw = await bundle.loadString(assetPath);
    _loadFromJsonString(raw);
  }

  void _loadFromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Tracker Radar dataset root must be a JSON object.',
      );
    }

    final rawDomains = decoded['domains'];
    if (rawDomains is! Map) {
      throw const FormatException(
        'Tracker Radar dataset missing "domains" map.',
      );
    }

    _domains.clear();
    for (final entry in rawDomains.entries) {
      final normalizedDomain = _normalizeHostname(entry.key.toString());
      if (normalizedDomain.isEmpty) continue;
      final value = entry.value;
      if (value is Map) {
        _domains[normalizedDomain] = TrackerEntityInfo.fromJson(
          normalizedDomain,
          Map<String, dynamic>.from(value),
        );
      }
    }
    _isLoaded = true;
  }

  static String _normalizeHostname(String hostname) {
    var normalized = hostname.trim().toLowerCase();
    while (normalized.endsWith('.')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    while (normalized.startsWith('.')) {
      normalized = normalized.substring(1);
    }
    return normalized;
  }

  @override
  TrackerEntityInfo? matchDomain(String hostname) {
    if (_domains.isEmpty) return null;
    var candidate = _normalizeHostname(hostname);
    while (candidate.isNotEmpty) {
      final match = _domains[candidate];
      if (match != null) {
        return match;
      }
      final dotIndex = candidate.indexOf('.');
      if (dotIndex < 0 || dotIndex + 1 >= candidate.length) {
        break;
      }
      candidate = candidate.substring(dotIndex + 1);
    }
    return null;
  }

  @override
  TrackerAuditResult summarizeDnsEvents(List<DnsQueryEvent> events) {
    if (events.isEmpty) {
      return TrackerAuditResult.empty(androidSourceLabel);
    }

    final enrichedEvents = <DnsQueryEvent>[];
    final entityAggs = <String, _EntityAccumulator>{};
    final appAggs = <String, _AppAccumulator>{};
    final uniqueMatchedDomains = <String>{};
    var trackerEventCount = 0;

    for (final event in events) {
      final matched = matchDomain(event.domain) ?? event.trackerInfo;
      final enriched =
          matched != null ? event.copyWith(trackerInfo: matched) : event;
      enrichedEvents.add(enriched);

      final appHint = event.foregroundAppHint?.trim();
      final hasAppHint = appHint != null && appHint.isNotEmpty;
      if (hasAppHint) {
        final appAcc = appAggs.putIfAbsent(
          appHint,
          () => _AppAccumulator(appHint),
        );
        appAcc.totalNetworkHits += 1;
        if (matched != null) {
          appAcc.trackerHits += 1;
          appAcc.trackerEntities.add(matched.entity);
        }
      }

      if (matched != null) {
        trackerEventCount += 1;
        uniqueMatchedDomains.add(matched.matchedDomain);
        final acc = entityAggs.putIfAbsent(
          matched.entity,
          () => _EntityAccumulator(matched.entity),
        );
        acc.addHit(
          info: matched,
          hits: 1,
          appIdentifier: hasAppHint ? appHint : null,
        );
      }
    }

    final topEntities = _buildSortedEntities(entityAggs);
    final appBreakdowns = _buildSortedApps(appAggs);

    return TrackerAuditResult(
      sourceLabel: androidSourceLabel,
      totalEvents: events.length,
      trackerEvents: trackerEventCount,
      uniqueTrackerDomains: uniqueMatchedDomains.length,
      topEntities: topEntities,
      appBreakdowns: appBreakdowns,
      recentDnsEvents: enrichedEvents,
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  TrackerAuditResult summarizeIosReport({
    required List<IosNetworkActivityEvent> networkEvents,
    required List<IosPrivacyAccessEvent> accessEvents,
  }) {
    if (networkEvents.isEmpty && accessEvents.isEmpty) {
      return TrackerAuditResult.empty(iosSourceLabel);
    }

    final entityAggs = <String, _EntityAccumulator>{};
    final appAggs = <String, _AppAccumulator>{};
    final uniqueMatchedDomains = <String>{};

    var totalNetworkHits = 0;
    var trackerNetworkHits = 0;

    for (final event in networkEvents) {
      final hits = event.hits < 0 ? 0 : event.hits;
      totalNetworkHits += hits;

      final matched = matchDomain(event.domain) ?? event.trackerInfo;
      final bundleId = event.bundleId.trim();
      final hasBundle = bundleId.isNotEmpty;

      if (hasBundle) {
        final appAcc = appAggs.putIfAbsent(
          bundleId,
          () => _AppAccumulator(bundleId),
        );
        appAcc.totalNetworkHits += hits;
        if (matched != null) {
          appAcc.trackerHits += hits;
          appAcc.trackerEntities.add(matched.entity);
        }
      }

      if (matched != null) {
        trackerNetworkHits += hits;
        uniqueMatchedDomains.add(matched.matchedDomain);
        final acc = entityAggs.putIfAbsent(
          matched.entity,
          () => _EntityAccumulator(matched.entity),
        );
        acc.addHit(
          info: matched,
          hits: hits,
          appIdentifier: hasBundle ? bundleId : null,
        );
      }
    }

    for (final access in accessEvents) {
      final bundleId = access.bundleId.trim();
      if (bundleId.isEmpty) continue;
      final category = access.category.trim().toLowerCase();
      if (category.isEmpty) continue;

      final appAcc = appAggs.putIfAbsent(
        bundleId,
        () => _AppAccumulator(bundleId),
      );
      appAcc.sensorAccessCounts[category] =
          (appAcc.sensorAccessCounts[category] ?? 0) + 1;
    }

    final topEntities = _buildSortedEntities(entityAggs);
    final appBreakdowns = _buildSortedApps(appAggs);

    return TrackerAuditResult(
      sourceLabel: iosSourceLabel,
      totalEvents: totalNetworkHits,
      trackerEvents: trackerNetworkHits,
      uniqueTrackerDomains: uniqueMatchedDomains.length,
      topEntities: topEntities,
      appBreakdowns: appBreakdowns,
      iosAccessEvents: List<IosPrivacyAccessEvent>.unmodifiable(accessEvents),
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  List<EntityHitSummary> _buildSortedEntities(
    Map<String, _EntityAccumulator> accs,
  ) {
    final list = accs.values.map((e) => e.build()).toList();
    list.sort((a, b) {
      final hitsCmp = b.totalHits.compareTo(a.totalHits);
      if (hitsCmp != 0) return hitsCmp;
      final fpCmp = b.maxFingerprintingScore.compareTo(
        a.maxFingerprintingScore,
      );
      if (fpCmp != 0) return fpCmp;
      return a.entity.compareTo(b.entity);
    });
    return list;
  }

  List<AppTrackerBreakdown> _buildSortedApps(
    Map<String, _AppAccumulator> accs,
  ) {
    final list = accs.values.map((e) => e.build()).toList();
    list.sort((a, b) {
      final trackerCmp = b.trackerHits.compareTo(a.trackerHits);
      if (trackerCmp != 0) return trackerCmp;
      final sensorA = a.sensorAccessCounts.values.fold<int>(0, (s, v) => s + v);
      final sensorB = b.sensorAccessCounts.values.fold<int>(0, (s, v) => s + v);
      final sensorCmp = sensorB.compareTo(sensorA);
      if (sensorCmp != 0) return sensorCmp;
      final netCmp = b.totalNetworkHits.compareTo(a.totalNetworkHits);
      if (netCmp != 0) return netCmp;
      return a.appIdentifier.compareTo(b.appIdentifier);
    });
    return list;
  }
}

class _EntityAccumulator {
  _EntityAccumulator(this.entity);

  final String entity;
  int totalHits = 0;
  final Set<String> uniqueDomains = {};
  final Set<String> categories = {};
  int maxFingerprintingScore = 0;
  String pricingRelevance = '';
  int _pricingRelevanceRank = -1;
  final Set<String> associatedApps = {};

  void addHit({
    required TrackerEntityInfo info,
    required int hits,
    String? appIdentifier,
  }) {
    totalHits += hits;
    uniqueDomains.add(info.matchedDomain);
    categories.addAll(info.categories);
    if (info.fingerprintingScore > maxFingerprintingScore) {
      maxFingerprintingScore = info.fingerprintingScore;
    }
    final rank = _relevanceRank(info.pricingRelevance);
    if (info.pricingRelevance.isNotEmpty && rank > _pricingRelevanceRank) {
      pricingRelevance = info.pricingRelevance;
      _pricingRelevanceRank = rank;
    }
    if (appIdentifier != null && appIdentifier.isNotEmpty) {
      associatedApps.add(appIdentifier);
    }
  }

  static int _relevanceRank(String relevance) {
    if (relevance.startsWith('極高')) return 4;
    if (relevance.startsWith('高')) return 3;
    if (relevance.startsWith('中')) return 2;
    if (relevance.startsWith('低')) return 1;
    return relevance.isEmpty ? -1 : 0;
  }

  EntityHitSummary build() {
    final sortedApps = associatedApps.toList()..sort();
    return EntityHitSummary(
      entity: entity,
      totalHits: totalHits,
      uniqueDomains: uniqueDomains.length,
      categories: categories.toList(),
      maxFingerprintingScore: maxFingerprintingScore,
      pricingRelevance: pricingRelevance,
      associatedApps: sortedApps,
    );
  }
}

class _AppAccumulator {
  _AppAccumulator(this.appIdentifier);

  final String appIdentifier;
  int totalNetworkHits = 0;
  int trackerHits = 0;
  final Set<String> trackerEntities = {};
  final Map<String, int> sensorAccessCounts = {};

  AppTrackerBreakdown build() {
    final sortedEntities = trackerEntities.toList()..sort();
    return AppTrackerBreakdown(
      appIdentifier: appIdentifier,
      totalNetworkHits: totalNetworkHits,
      trackerHits: trackerHits,
      trackerEntities: sortedEntities,
      sensorAccessCounts: Map<String, int>.unmodifiable(sensorAccessCounts),
    );
  }
}
