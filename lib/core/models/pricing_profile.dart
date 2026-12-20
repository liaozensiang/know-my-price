// Shared immutable models for Module D: Device Fingerprint & Explainable Dynamic Pricing Profile Report.

class DeviceFingerprintResult {
  const DeviceFingerprintResult({
    required this.sha256Hash,
    required this.estimatedEntropyBits,
    required this.uniquenessTier,
    required this.contributingSignals,
  });

  final String sha256Hash;
  final double estimatedEntropyBits;
  final String uniquenessTier; // e.g. "高獨特性", "中度可辨識", "一般"
  final Map<String, String> contributingSignals;
}

class EvidenceItem {
  const EvidenceItem({
    required this.signalName,
    required this.observedValue,
    required this.impactPoints,
    required this.pricingInterpretation,
    required this.sourceModule, // "A" | "B" | "C"
  });

  final String signalName;
  final String observedValue;
  final int impactPoints; // positive increases risk/score, negative lowers it
  final String pricingInterpretation;
  final String sourceModule;
}

class PricingDimensionScore {
  const PricingDimensionScore({
    required this.id, // "affluence" | "urgency" | "exposure"
    required this.title,
    required this.score, // 0..100
    required this.levelLabel,
    required this.summary,
    required this.evidences,
  });

  final String id;
  final String title;
  final int score;
  final String levelLabel;
  final String summary;
  final List<EvidenceItem> evidences;
}

class DynamicPricingReport {
  const DynamicPricingReport({
    required this.overallRiskScore, // 0..100
    required this.personaHeadline,
    required this.personaNarrative,
    required this.fingerprint,
    required this.affluence,
    required this.urgency,
    required this.exposure,
    required this.actionableTips,
    required this.generatedAtMs,
    this.isDemoData = false,
  });

  final int overallRiskScore;
  final String personaHeadline;
  final String personaNarrative;
  final DeviceFingerprintResult fingerprint;
  final PricingDimensionScore affluence;
  final PricingDimensionScore urgency;
  final PricingDimensionScore exposure;
  final List<String> actionableTips;
  final int generatedAtMs;
  final bool isDemoData;

  List<PricingDimensionScore> get dimensions => [affluence, urgency, exposure];
}
