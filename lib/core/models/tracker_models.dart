// Shared immutable models for Module B: DNS Monitoring, iOS App Privacy Report (.ndjson), and Tracker Radar matching.

class TrackerEntityInfo {
  const TrackerEntityInfo({
    required this.matchedDomain,
    required this.entity,
    required this.categories,
    required this.fingerprintingScore,
    required this.prevalence,
    required this.pricingRelevance,
  });

  final String matchedDomain;
  final String entity;
  final List<String> categories;
  final int fingerprintingScore; // 0..3
  final double prevalence; // 0.0..1.0
  final String pricingRelevance;

  bool get isHighPricingRisk =>
      categories.any(
        (c) =>
            c.contains('Advertising') ||
            c.contains('Data Broker') ||
            c.contains('Attribution') ||
            c.contains('Personalization') ||
            c.contains('Retargeting') ||
            c.contains('Fingerprinting') ||
            c.contains('CRM'),
      ) ||
      fingerprintingScore >= 3;

  factory TrackerEntityInfo.fromJson(
    String domain,
    Map<String, dynamic> json,
  ) {
    return TrackerEntityInfo(
      matchedDomain: domain,
      entity: (json['entity'] as String?) ?? 'Unknown Entity',
      categories: ((json['categories'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      fingerprintingScore: (json['fingerprinting'] as num?)?.toInt() ?? 0,
      prevalence: (json['prevalence'] as num?)?.toDouble() ?? 0.0,
      pricingRelevance: (json['pricingRelevance'] as String?) ?? '',
    );
  }
}

class DnsQueryEvent {
  const DnsQueryEvent({
    this.id,
    required this.domain,
    required this.queryType,
    required this.timestampMs,
    this.foregroundAppHint,
    this.trackerInfo,
  });

  final int? id;
  final String domain;
  final String queryType;
  final int timestampMs;
  final String? foregroundAppHint;
  final TrackerEntityInfo? trackerInfo;

  bool get isTracker => trackerInfo != null;

  DnsQueryEvent copyWith({
    int? id,
    TrackerEntityInfo? trackerInfo,
  }) {
    return DnsQueryEvent(
      id: id ?? this.id,
      domain: domain,
      queryType: queryType,
      timestampMs: timestampMs,
      foregroundAppHint: foregroundAppHint,
      trackerInfo: trackerInfo ?? this.trackerInfo,
    );
  }

  factory DnsQueryEvent.fromMap(Map<String, dynamic> map) {
    return DnsQueryEvent(
      id: (map['id'] as num?)?.toInt(),
      domain: ((map['domain'] as String?) ?? '').trim().toLowerCase(),
      queryType: (map['queryType'] as String?) ?? 'A',
      timestampMs:
          (map['timestampMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      foregroundAppHint: map['foregroundAppHint'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'domain': domain,
        'queryType': queryType,
        'timestampMs': timestampMs,
        'foregroundAppHint': foregroundAppHint,
      };
}

class IosPrivacyAccessEvent {
  const IosPrivacyAccessEvent({
    required this.bundleId,
    required this.category,
    required this.timestampMs,
    this.accessKind,
  });

  final String bundleId;
  final String category; // e.g., location, photos, contacts, camera, microphone
  final int timestampMs;
  final String? accessKind; // e.g., intervalBegin, intervalEnd, event
}

class IosNetworkActivityEvent {
  const IosNetworkActivityEvent({
    required this.bundleId,
    required this.domain,
    required this.hits,
    required this.firstTimestampMs,
    required this.lastTimestampMs,
    this.context,
    this.trackerInfo,
  });

  final String bundleId;
  final String domain;
  final int hits;
  final int firstTimestampMs;
  final int lastTimestampMs;
  final String? context;
  final TrackerEntityInfo? trackerInfo;

  bool get isTracker => trackerInfo != null;
}

class EntityHitSummary {
  const EntityHitSummary({
    required this.entity,
    required this.totalHits,
    required this.uniqueDomains,
    required this.categories,
    required this.maxFingerprintingScore,
    required this.pricingRelevance,
    this.associatedApps = const [],
  });

  final String entity;
  final int totalHits;
  final int uniqueDomains;
  final List<String> categories;
  final int maxFingerprintingScore;
  final String pricingRelevance;
  final List<String> associatedApps;
}

class AppTrackerBreakdown {
  const AppTrackerBreakdown({
    required this.appIdentifier,
    required this.totalNetworkHits,
    required this.trackerHits,
    required this.trackerEntities,
    required this.sensorAccessCounts,
  });

  final String appIdentifier;
  final int totalNetworkHits;
  final int trackerHits;
  final List<String> trackerEntities;
  final Map<String, int> sensorAccessCounts;
}

class TrackerAuditResult {
  const TrackerAuditResult({
    required this.sourceLabel, // e.g., "Android DNS Monitor" | "iOS App Privacy Report"
    required this.totalEvents,
    required this.trackerEvents,
    required this.uniqueTrackerDomains,
    required this.topEntities,
    this.appBreakdowns = const [],
    this.recentDnsEvents = const [],
    this.iosAccessEvents = const [],
    required this.generatedAtMs,
  });

  final String sourceLabel;
  final int totalEvents;
  final int trackerEvents;
  final int uniqueTrackerDomains;
  final List<EntityHitSummary> topEntities;
  final List<AppTrackerBreakdown> appBreakdowns;
  final List<DnsQueryEvent> recentDnsEvents;
  final List<IosPrivacyAccessEvent> iosAccessEvents;
  final int generatedAtMs;

  double get trackerRatio =>
      totalEvents == 0 ? 0.0 : (trackerEvents / totalEvents).clamp(0.0, 1.0);

  factory TrackerAuditResult.empty(String sourceLabel) => TrackerAuditResult(
        sourceLabel: sourceLabel,
        totalEvents: 0,
        trackerEvents: 0,
        uniqueTrackerDomains: 0,
        topEntities: const [],
        generatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
}

class DnsVpnStatus {
  const DnsVpnStatus({
    required this.supported,
    required this.isRunning,
    required this.totalQueriesCaptured,
    required this.privateDnsMode,
  });

  final bool supported;
  final bool isRunning;
  final int totalQueriesCaptured;
  final String privateDnsMode;

  factory DnsVpnStatus.fromMap(Map<String, dynamic> map) {
    return DnsVpnStatus(
      supported: (map['supported'] as bool?) ?? false,
      isRunning: (map['isRunning'] as bool?) ?? false,
      totalQueriesCaptured:
          (map['totalQueriesCaptured'] as num?)?.toInt() ?? 0,
      privateDnsMode: (map['privateDnsMode'] as String?) ?? 'unknown',
    );
  }
}
