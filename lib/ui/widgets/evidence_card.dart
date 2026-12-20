import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../theme/app_theme.dart';

/// Reusable explainable evidence card for Module D and dimension breakdowns.
class EvidenceCard extends StatelessWidget {
  const EvidenceCard({
    super.key,
    required this.evidence,
  });

  final EvidenceItem evidence;

  @override
  Widget build(BuildContext context) {
    final moduleColor = AppTheme.moduleColor(evidence.sourceModule);
    final impact = evidence.impactPoints;
    final impactColor = impact > 0
        ? (impact >= 12 ? AppTheme.riskHigh : AppTheme.riskMedium)
        : (impact < 0 ? AppTheme.riskLow : AppTheme.textMuted);
    final impactText = impact > 0 ? '+$impact' : '$impact';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: moduleColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: moduleColor.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        '模組 ${evidence.sourceModule.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: moduleColor,
                        ),
                      ),
                    ),
                    Text(
                      evidence.signalName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: impactColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: impactColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  '$impactText 分',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: impactColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.background.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '觀測值：${evidence.observedValue}',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.accentSky,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            evidence.pricingInterpretation,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
