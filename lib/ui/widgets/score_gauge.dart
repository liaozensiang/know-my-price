import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Radial arc score gauge rendered with [CustomPainter].
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({
    super.key,
    required this.score,
    this.size = 188,
    this.subtitle,
  });

  final int score;
  final double size;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final clamped = score.clamp(0, 100);
    final accent = AppTheme.riskColor(clamped);
    final label = subtitle ?? AppTheme.riskLabel(clamped);

    return SizedBox(
      width: size,
      height: size * 0.88,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ScoreGaugePainter(
                progress: clamped / 100.0,
                accentColor: accent,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$clamped',
                  style: TextStyle(
                    fontSize: size * 0.24,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                    height: 1.0,
                    letterSpacing: -1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '/ 100 綜合風險',
                  style: TextStyle(
                    fontSize: size * 0.062,
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreGaugePainter extends CustomPainter {
  const _ScoreGaugePainter({
    required this.progress,
    required this.accentColor,
  });

  final double progress;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.56);
    final radius = math.min(size.width, size.height) * 0.44;
    const strokeWidth = 14.0;
    const startAngle = 150 * math.pi / 180;
    const sweepAngle = 240 * math.pi / 180;

    final rect = Rect.fromCircle(center: center, radius: radius);

    // Subtle outer ticks
    final tickPaint = Paint()
      ..color = AppTheme.border
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const tickCount = 24;
    for (var i = 0; i <= tickCount; i++) {
      final angle = startAngle + (sweepAngle * (i / tickCount));
      final outer = Offset(
        center.dx + math.cos(angle) * (radius + 11),
        center.dy + math.sin(angle) * (radius + 11),
      );
      final inner = Offset(
        center.dx + math.cos(angle) * (radius + (i % 6 == 0 ? 5 : 8)),
        center.dy + math.sin(angle) * (radius + (i % 6 == 0 ? 5 : 8)),
      );
      canvas.drawLine(inner, outer, tickPaint);
    }

    // Track arc
    final trackPaint = Paint()
      ..color = AppTheme.surfaceElevated
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, trackPaint);

    // Progress arc with subtle glow
    if (progress > 0) {
      final activeSweep = sweepAngle * progress.clamp(0.0, 1.0);
      final glowPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(rect, startAngle, activeSweep, false, glowPaint);

      final progressPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, activeSweep, false, progressPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScoreGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor;
  }
}
