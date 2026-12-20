import 'dart:convert';
import 'dart:io';

import '../contracts/service_contracts.dart';
import '../models/models.dart';

/// Parses Apple iOS App Privacy Report exports (`.ndjson` or JSON-array `.json`)
/// into a unified [TrackerAuditResult] via [TrackerMatcherService].
class DefaultIosPrivacyReportParser implements IosPrivacyReportParser {
  const DefaultIosPrivacyReportParser();

  @override
  TrackerAuditResult parseNdjsonString(
    String ndjsonContent,
    TrackerMatcherService matcher,
  ) {
    final cleaned = _stripBom(ndjsonContent);
    final trimmed = cleaned.trim();
    if (trimmed.isEmpty) {
      return matcher.summarizeIosReport(
        networkEvents: const [],
        accessEvents: const [],
      );
    }

    final networkEvents = <IosNetworkActivityEvent>[];
    final accessEvents = <IosPrivacyAccessEvent>[];

    // Tolerate a JSON array wrapper if someone converted .ndjson into .json.
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              _collectRecord(
                Map<String, dynamic>.from(item),
                networkEvents,
                accessEvents,
              );
            }
          }
          return matcher.summarizeIosReport(
            networkEvents: networkEvents,
            accessEvents: accessEvents,
          );
        }
      } on FormatException {
        // Fall through to line-by-line NDJSON parsing.
      }
    }

    for (final rawLine in LineSplitter.split(cleaned)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      try {
        final decoded = jsonDecode(line);
        if (decoded is Map) {
          _collectRecord(
            Map<String, dynamic>.from(decoded),
            networkEvents,
            accessEvents,
          );
        }
      } on FormatException {
        // Skip malformed lines gracefully.
      }
    }

    return matcher.summarizeIosReport(
      networkEvents: networkEvents,
      accessEvents: accessEvents,
    );
  }

  @override
  Future<TrackerAuditResult> parseNdjsonFile(
    String filePath,
    TrackerMatcherService matcher,
  ) async {
    final file = File(filePath);
    final content = await file.readAsString();
    return parseNdjsonString(content, matcher);
  }

  void _collectRecord(
    Map<String, dynamic> record,
    List<IosNetworkActivityEvent> networkEvents,
    List<IosPrivacyAccessEvent> accessEvents,
  ) {
    final rawType = (record['type'] as String?)?.trim().toLowerCase() ?? '';
    final accessor = record['accessor'];
    final accessorId = accessor is Map
        ? (accessor['identifier'] as String?)?.trim()
        : null;
    final directBundleId =
        ((record['bundleID'] ?? record['bundleId']) as String?)?.trim();

    final isNetworkActivity =
        rawType == 'networkactivity' ||
        (rawType.isEmpty && record['domain'] is String);
    final isAccess =
        rawType == 'access' ||
        (rawType.isEmpty &&
            record['category'] is String &&
            record['domain'] == null);

    if (isNetworkActivity) {
      final rawDomain = (record['domain'] as String?)?.trim().toLowerCase();
      if (rawDomain == null || rawDomain.isEmpty) return;

      var domain = rawDomain;
      while (domain.endsWith('.')) {
        domain = domain.substring(0, domain.length - 1);
      }
      if (domain.isEmpty) return;

      final bundleId = _firstNonEmpty([directBundleId, accessorId]) ??
          'unknown.app';
      final rawHits = (record['hits'] as num?)?.toInt();
      final hits = (rawHits == null || rawHits <= 0) ? 1 : rawHits;

      final timeStampMs = _parseTimestampMs(record['timeStamp']);
      final firstMs =
          _parseTimestampMs(record['firstTimeStamp']) ?? timeStampMs ?? 0;
      final lastMs =
          _parseTimestampMs(record['lastTimeStamp']) ?? timeStampMs ?? firstMs;

      networkEvents.add(
        IosNetworkActivityEvent(
          bundleId: bundleId,
          domain: domain,
          hits: hits,
          firstTimestampMs: firstMs,
          lastTimestampMs: lastMs,
          context: (record['context'] as String?)?.trim(),
        ),
      );
      return;
    }

    if (isAccess) {
      final category = (record['category'] as String?)?.trim().toLowerCase();
      if (category == null || category.isEmpty) return;

      final bundleId = _firstNonEmpty([accessorId, directBundleId]) ??
          'unknown.app';
      final timestampMs = _parseTimestampMs(record['timeStamp']) ??
          _parseTimestampMs(record['firstTimeStamp']) ??
          0;
      final kind = (record['kind'] as String?)?.trim();

      accessEvents.add(
        IosPrivacyAccessEvent(
          bundleId: bundleId,
          category: category,
          timestampMs: timestampMs,
          accessKind: kind,
        ),
      );
    }
  }

  static String _stripBom(String content) {
    if (content.startsWith('\uFEFF')) {
      return content.substring(1);
    }
    return content;
  }

  static String? _firstNonEmpty(List<String?> candidates) {
    for (final c in candidates) {
      if (c != null && c.isNotEmpty) return c;
    }
    return null;
  }

  static int? _parseTimestampMs(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      return _epochNumToMs(raw);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final parsedDt = DateTime.tryParse(trimmed);
      if (parsedDt != null) {
        return parsedDt.millisecondsSinceEpoch;
      }
      final parsedNum = num.tryParse(trimmed);
      if (parsedNum != null) {
        return _epochNumToMs(parsedNum);
      }
    }
    return null;
  }

  static int _epochNumToMs(num value) {
    if (value == 0) return 0;
    // Treat values >= 1e11 as already in milliseconds; smaller epoch values as seconds.
    if (value.abs() >= 100000000000) {
      return value.round();
    }
    return (value * 1000).round();
  }
}
