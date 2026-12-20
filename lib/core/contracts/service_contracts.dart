import '../models/models.dart';

/// Shared service contracts locked in Stage 0 so parallel agents (Parsers/DB,
/// Scoring/Report, and UI) compile cleanly against identical interfaces.

abstract class TrackerMatcherService {
  Future<void> ensureLoaded();

  bool get isLoaded;

  int get domainCount;

  /// Matches a queried hostname (including subdomains) against the compact Tracker Radar DB.
  TrackerEntityInfo? matchDomain(String hostname);

  /// Aggregates Android DNS query events into a structured TrackerAuditResult.
  TrackerAuditResult summarizeDnsEvents(List<DnsQueryEvent> events);

  /// Aggregates iOS App Privacy Report events into a structured TrackerAuditResult.
  TrackerAuditResult summarizeIosReport({
    required List<IosNetworkActivityEvent> networkEvents,
    required List<IosPrivacyAccessEvent> accessEvents,
  });
}

abstract class LocalDatabaseService {
  Future<void> init();

  Future<void> insertDnsEvent(DnsQueryEvent event);

  Future<void> insertDnsEvents(List<DnsQueryEvent> events);

  Future<List<DnsQueryEvent>> getRecentDnsEvents({int limit = 500});

  Future<int> getDnsEventCount();

  Future<void> clearDnsEvents();

  Future<void> close();
}

abstract class IosPrivacyReportParser {
  /// Parses iOS App Privacy Report (.ndjson) text content into a TrackerAuditResult.
  TrackerAuditResult parseNdjsonString(
    String ndjsonContent,
    TrackerMatcherService matcher,
  );

  /// Reads a file from disk (supports .ndjson or .json) and parses it.
  Future<TrackerAuditResult> parseNdjsonFile(
    String filePath,
    TrackerMatcherService matcher,
  );
}

class AutoParsedCloudFile {
  const AutoParsedCloudFile({
    this.metaSummary,
    this.googleSummary,
    this.iosTrackerAudit,
    required this.detectedType, // "meta" | "google" | "ios_ndjson" | "unknown"
    required this.message,
  });

  final MetaExportSummary? metaSummary;
  final GoogleTakeoutSummary? googleSummary;
  final TrackerAuditResult? iosTrackerAudit;
  final String detectedType;
  final String message;
}

abstract class CloudExportParser {
  MetaExportSummary parseMetaJsonMap(Map<String, String> fileNameToContent);

  GoogleTakeoutSummary parseGoogleJsonMap(Map<String, String> fileNameToContent);

  /// Imports a user-selected file path (.json, .ndjson, or .zip) and auto-detects
  /// whether it contains Meta export, Google Takeout, or iOS App Privacy Report.
  Future<AutoParsedCloudFile> parseFileFromPath(
    String filePath,
    TrackerMatcherService matcher,
  );
}

abstract class DeviceFingerprintService {
  DeviceFingerprintResult compute(PassiveDeviceSignals passive);
}

abstract class PricingScoringEngine {
  DynamicPricingReport evaluate({
    required DeviceSnapshot device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
    bool isDemoData = false,
  });
}

abstract class ReportExporter {
  String toMarkdown(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  });

  String toHtml(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  });
}
