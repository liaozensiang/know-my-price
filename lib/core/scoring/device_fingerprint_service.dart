import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../contracts/service_contracts.dart';
import '../models/models.dart';

/// Deterministic SHA-256 device fingerprint generator and entropy estimator
/// built strictly from Level-0 passive device signals.
class Sha256DeviceFingerprintService implements DeviceFingerprintService {
  const Sha256DeviceFingerprintService();

  static const String tierVeryHigh = '極高獨特性（跨 App 幾乎可直接鎖定）';
  static const String tierHigh = '高可辨識度';
  static const String tierModerate = '中度可辨識度';

  @override
  DeviceFingerprintResult compute(PassiveDeviceSignals passive) {
    final canonicalSignals = _buildCanonicalSignals(passive);
    final payload = jsonEncode(canonicalSignals);
    final digest = sha256.convert(utf8.encode(payload)).toString();
    final entropyBits = _estimateEntropyBits(passive, canonicalSignals);
    final uniquenessTier = _classifyUniquenessTier(entropyBits);

    return DeviceFingerprintResult(
      sha256Hash: digest,
      estimatedEntropyBits: entropyBits,
      uniquenessTier: uniquenessTier,
      contributingSignals: Map<String, String>.unmodifiable(canonicalSignals),
    );
  }

  Map<String, String> _buildCanonicalSignals(PassiveDeviceSignals p) {
    String normalize(String? value, {bool lower = false}) {
      final trimmed = (value ?? '').trim();
      if (trimmed.isEmpty) return 'unknown';
      return lower ? trimmed.toLowerCase() : trimmed;
    }

    final screenPx = (p.screenWidthPx > 0 && p.screenHeightPx > 0)
        ? '${p.screenWidthPx}x${p.screenHeightPx}'
        : 'unknown';

    return <String, String>{
      'platform': normalize(p.platform, lower: true),
      'manufacturer': normalize(p.manufacturer),
      'modelIdentifier': normalize(p.modelIdentifier),
      'osVersion': normalize(p.osVersion),
      'screenPx': screenPx,
      'pixelRatio': p.devicePixelRatio.toStringAsFixed(2),
      'locale': normalize(p.locale),
      'timezone': normalize(p.timezone),
      'fontScale': p.fontScale.toStringAsFixed(2),
      'darkMode': p.isDarkMode ? 'dark' : 'light',
      'totalMemoryMb':
          p.totalMemoryMb != null && p.totalMemoryMb! > 0
              ? '${p.totalMemoryMb}'
              : 'unknown',
      'totalStorageGb':
          p.totalStorageGb != null && p.totalStorageGb! > 0
              ? '${p.totalStorageGb}'
              : 'unknown',
      'carrierName': normalize(p.carrierName),
    };
  }

  double _estimateEntropyBits(
    PassiveDeviceSignals p,
    Map<String, String> canonical,
  ) {
    double bits = 0.0;

    bool isKnown(String key) {
      final v = canonical[key];
      return v != null && v.isNotEmpty && v.toLowerCase() != 'unknown';
    }

    // Platform + manufacturer baseline (~1.2 bits)
    if (isKnown('platform')) bits += 0.5;
    if (isKnown('manufacturer')) bits += 0.7;

    // Hardware model identifier (~7.5 bits for specific hardware identifiers)
    if (isKnown('modelIdentifier')) {
      final lowerModel = canonical['modelIdentifier']!.toLowerCase();
      final isGeneric =
          lowerModel == 'generic' ||
          lowerModel.contains('emulator') ||
          lowerModel.contains('sdk_gphone');
      bits += isGeneric ? 2.5 : 7.5;
    }

    // Screen resolution + pixel ratio (~4.5 bits)
    if (isKnown('screenPx')) {
      bits += 3.3;
      if (p.devicePixelRatio > 0) {
        bits += 1.2;
      }
    }

    // OS version granularity (~4.0 bits for patch-level versions, ~2.8 for major)
    if (isKnown('osVersion')) {
      final os = canonical['osVersion']!;
      final hasMinorOrPatch = os.contains('.') || os.contains('(');
      bits += hasMinorOrPatch ? 4.0 : 2.8;
    }

    // Locale + timezone (~4.2 bits)
    if (isKnown('locale')) bits += 2.2;
    if (isKnown('timezone')) bits += 2.0;

    // Hardware memory + storage (~3.5 bits)
    if (isKnown('totalMemoryMb')) bits += 1.8;
    if (isKnown('totalStorageGb')) bits += 1.7;

    // Font scale + dark mode (~1.5 bits; non-default accessibility font scale adds extra rarity)
    bits += 0.7; // darkMode
    bits += (p.fontScale - 1.0).abs() >= 0.05 ? 1.4 : 0.8;

    // Mobile carrier (~2.5 bits)
    if (isKnown('carrierName')) bits += 2.5;

    return double.parse(bits.toStringAsFixed(1));
  }

  String _classifyUniquenessTier(double entropyBits) {
    if (entropyBits >= 22.0) {
      return tierVeryHigh;
    }
    if (entropyBits >= 16.0) {
      return tierHigh;
    }
    return tierModerate;
  }
}
