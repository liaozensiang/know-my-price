import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/models/models.dart';
import '../../state/app_controller.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/evidence_card.dart';
import '../../ui/widgets/section_header.dart';

/// Module D — Explainable Dynamic Pricing Report with 3-dimension evidence chains,
/// actionable anti-dynamic-pricing tips, and HTML/Markdown report export.
class PricingReportScreen extends StatelessWidget {
  const PricingReportScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final report = controller.pricingReport;

    if (report == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.description_outlined,
                size: 40,
                color: AppTheme.textMuted,
              ),
              const SizedBox(height: 12),
              const Text(
                '尚未產出動態定價剖析報告',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => controller.refreshDeviceSignals(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('立即掃描並產出報告'),
              ),
            ],
          ),
        ),
      );
    }

    final generatedText = DateFormat('yyyy/MM/dd HH:mm').format(
      DateTime.fromMillisecondsSinceEpoch(report.generatedAtMs),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildReportHeaderCard(report, generatedText),
        const SizedBox(height: 20),
        const SectionHeader(
          title: '可解釋證據鏈（Evidence Chain）',
          subtitle: '每一分皆可追溯至模組 A / B / C 的具體觀測值與商業演算法邏輯',
          icon: Icons.account_tree_outlined,
          accentColor: AppTheme.accentSky,
        ),
        const SizedBox(height: 12),
        ...report.dimensions.map(
          (dim) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _DimensionEvidenceSection(dimension: dim),
          ),
        ),
        const SizedBox(height: 6),
        const SectionHeader(
          title: '反動態定價實戰建議',
          subtitle: '依你的裝置與追蹤輪廓客製化的降價與隱私防禦行動',
          icon: Icons.shield_outlined,
          accentColor: AppTheme.riskLow,
        ),
        const SizedBox(height: 10),
        _buildActionableTipsCard(report.actionableTips),
        const SizedBox(height: 20),
        _buildExportBar(context),
      ],
    );
  }

  Widget _buildReportHeaderCard(
    DynamicPricingReport report,
    String generatedText,
  ) {
    final accent = AppTheme.riskColor(report.overallRiskScore);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Column(
                  children: [
                    Text(
                      '${report.overallRiskScore}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: accent,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '風險分',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.personaHeadline,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '產出時間：$generatedText${report.isDemoData ? " · 示範模擬資料" : " · 本機實測"}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            report.personaNarrative,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionableTipsCard(List<String> tips) {
    if (tips.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text(
          '目前無特別高風險項目，維持良好隱私習慣即可。',
          style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.riskLow.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < tips.length; i++) ...[
            if (i > 0) const Divider(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.riskLow.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.riskLow,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tips[i],
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExportBar(BuildContext context) {
    final busy = controller.isExportingReport;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '離線匯出與分享報告',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '產出獨立的 HTML 視覺化網頁報告或 Markdown 文字檔，透過系統分享保存或寄給自己。',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => controller.exportAndShareReport(asHtml: true),
                  icon: const Icon(Icons.html_rounded, size: 18),
                  label: const Text(
                    '匯出 HTML 報告',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => controller.exportAndShareReport(asHtml: false),
                  icon: const Icon(Icons.article_outlined, size: 18),
                  label: const Text(
                    '匯出 Markdown 報告',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: () => _showMarkdownPreview(context),
              icon: const Icon(Icons.preview_rounded, size: 17),
              label: const Text('本機預覽 Markdown 報告全文'),
            ),
          ),
        ],
      ),
    );
  }

  void _showMarkdownPreview(BuildContext context) {
    final md = controller.generateReportPreview(asHtml: false) ?? '尚無內容';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Markdown 報告預覽',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '複製全文',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: md));
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已複製 Markdown 報告全文')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 19),
                      ),
                      IconButton(
                        tooltip: '關閉',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      child: SelectableText(
                        md,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _DimensionEvidenceSection extends StatelessWidget {
  const _DimensionEvidenceSection({required this.dimension});

  final PricingDimensionScore dimension;

  @override
  Widget build(BuildContext context) {
    final score = dimension.score.clamp(0, 100);
    final accent = AppTheme.riskColor(score);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dimension.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${dimension.levelLabel} · $score/100',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: score / 100.0,
              minHeight: 6,
              backgroundColor: AppTheme.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dimension.summary,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          if (dimension.evidences.isEmpty)
            const Text(
              '此維度目前尚無額外加減分證據。',
              style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
            )
          else
            ...dimension.evidences.map(
              (ev) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: EvidenceCard(evidence: ev),
              ),
            ),
        ],
      ),
    );
  }
}
