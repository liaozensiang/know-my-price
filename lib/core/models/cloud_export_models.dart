// Shared immutable models for Module C: Meta (FB/IG) & Google Takeout local-first parsing.

class OffMetaCompanyEvent {
  const OffMetaCompanyEvent({
    required this.companyName,
    required this.eventCount,
    required this.eventTypes,
    this.lastEventTimestampMs,
  });

  final String companyName;
  final int eventCount;
  final List<String> eventTypes;
  final int? lastEventTimestampMs;
}

class MetaExportSummary {
  const MetaExportSummary({
    required this.adInterests,
    required this.offMetaCompanies,
    required this.customAudienceAdvertisers,
    required this.totalOffMetaEvents,
    required this.parsedFiles,
    required this.parsedAtMs,
  });

  final List<String> adInterests;
  final List<OffMetaCompanyEvent> offMetaCompanies;
  final List<String> customAudienceAdvertisers;
  final int totalOffMetaEvents;
  final List<String> parsedFiles;
  final int parsedAtMs;

  bool get isEmpty =>
      adInterests.isEmpty &&
      offMetaCompanies.isEmpty &&
      customAudienceAdvertisers.isEmpty;
}

class GoogleTakeoutSummary {
  const GoogleTakeoutSummary({
    required this.totalActivityRecords,
    required this.topSearchKeywords,
    required this.shoppingAndTravelSignals,
    required this.activeHourHistogram,
    required this.locationPointCount,
    required this.estimatedUniquePlaces,
    required this.parsedFiles,
    required this.parsedAtMs,
  });

  final int totalActivityRecords;
  final Map<String, int> topSearchKeywords;
  final List<String> shoppingAndTravelSignals;
  final Map<int, int> activeHourHistogram; // hour 0..23 -> count
  final int locationPointCount;
  final int estimatedUniquePlaces;
  final List<String> parsedFiles;
  final int parsedAtMs;

  bool get isEmpty =>
      totalActivityRecords == 0 &&
      locationPointCount == 0 &&
      shoppingAndTravelSignals.isEmpty;
}

class CloudProfileResult {
  const CloudProfileResult({
    this.metaSummary,
    this.googleSummary,
  });

  final MetaExportSummary? metaSummary;
  final GoogleTakeoutSummary? googleSummary;

  bool get hasAnyData =>
      (metaSummary != null && !metaSummary!.isEmpty) ||
      (googleSummary != null && !googleSummary!.isEmpty);
}
