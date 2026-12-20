import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../../state/app_controller.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/score_gauge.dart';
import '../../ui/widgets/section_header.dart';

/// Main overview screen displaying Local-First badge, Demo Mode switch,
/// overall risk gauge, 3 pricing dimensions, and module completeness checklist.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final report = controller.pricingReport;
    final snapshot = controller.deviceSnapshot;
    final tracker = controller.trackerAudit;
    final cloud = controller.cloudProfile;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildTopStatusBar(context),
        const SizedBox(height: 14),
        if (controller.isLoading && report == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          _buildHeroRiskCard(context, report),
          const SizedBox(height: 20),
          const SectionHeader(
            title: '三大動態定價剖析維度',
            subtitle: '點擊任一卡片可檢視完整證據鏈與商業演算法解讀',
            icon: Icons.radar_rounded,
          ),
          const SizedBox(height: 12),
          if (report != null)
            ...report.dimensions.map(
              (dim) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DimensionSummaryCard(
                  dimension: dim,
                  onTap: () => onNavigateTab(4),
                ),
              ),
            )
          else
            _buildEmptyReportHint(),
          const SizedBox(height: 14),
          const SectionHeader(
            title: '三層資料完整度檢核',
            subtitle: '蒐集越多本機訊號，越能還原演算法眼中的你',
            icon: Icons.layers_outlined,
          ),
          const SizedBox(height: 12),
          _buildCompletenessCard(
            snapshot: snapshot,
            tracker: tracker,
            cloud: cloud,
          ),
        ],
      ],
    );
  }

  Widget _buildTopStatusBar(BuildContext context) {
    final isDemo = controller.isDemoMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.riskLow.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppTheme.riskLow.withValues(alpha: 0.45),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  size: 15,
                  color: AppTheme.riskLow,
                ),
                SizedBox(width: 6),
                Text(
                  '100% 本機離線運算',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.riskLow,
                  ),
                ),
              ],
            ),
          ),
          FilterChip(
            key: const Key('demo_mode_chip'),
            selected: isDemo,
            showCheckmark: false,
            avatar: Icon(
              isDemo ? Icons.science_rounded : Icons.smartphone_rounded,
              size: 16,
              color: isDemo ? AppTheme.riskMedium : AppTheme.accentSky,
            ),
            label: Text(
              isDemo ? '示範模式：開啟' : '示範模式：關閉',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDemo ? AppTheme.riskMedium : AppTheme.textPrimary,
              ),
            ),
            selectedColor: AppTheme.riskMedium.withValues(alpha: 0.16),
            side: BorderSide(
              color: isDemo
                  ? AppTheme.riskMedium.withValues(alpha: 0.6)
                  : AppTheme.border,
            ),
            onSelected: (value) => controller.toggleDemoMode(value),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroRiskCard(
    BuildContext context,
    DynamicPricingReport? report,
  ) {
    final score = report?.overallRiskScore ?? 0;
    final headline = report?.personaHeadline ?? '尚未完成裝置剖析';
    final narrative =
        report?.personaNarrative ?? '請先刷新裝置訊號或開啟「示範模式」體驗三層動態定價剖繪。';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.surfaceElevated,
            AppTheme.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.riskColor(score).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: [
          if (controller.isDemoMode) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.riskMedium.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.riskMedium.withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                '模擬展示中｜目前呈現三層完整模擬足跡（點擊上方可切回真實手機）',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.riskMedium,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          ScoreGauge(score: score, size: 192),
          const SizedBox(height: 8),
          Text(
            headline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            narrative,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => onNavigateTab(4),
                icon: const Icon(Icons.assignment_outlined, size: 18),
                label: const Text('查看完整證據報告'),
              ),
              OutlinedButton.icon(
                onPressed: controller.isRefreshingSignals
                    ? null
                    : () => controller.refreshDeviceSignals(),
                icon: controller.isRefreshingSignals
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重新掃描'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyReportHint() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: const Text(
        '尚未產生分析報告，請點擊「重新掃描」或開啟「示範模式」。',
        style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
      ),
    );
  }

  Widget _buildCompletenessCard({
    required DeviceSnapshot? snapshot,
    required TrackerAuditResult? tracker,
    required CloudProfileResult cloud,
  }) {
    final hasPassive = snapshot != null;
    final hasActive =
        (snapshot?.active?.locationPermissionGranted ?? false) ||
        (snapshot?.active?.usageStatsGranted ?? false);
    final hasTracker = tracker != null && tracker.totalEvents > 0;
    final hasCloud = cloud.hasAnyData;

    final deviceDetail = !hasPassive
        ? '尚未取得裝置訊號'
        : hasActive
        ? '已擷取 Level 0 零權限 + Level 1 進階授權訊號'
        : '已擷取 Level 0 零權限訊號（可進一步授權定位／使用紀錄）';

    final trackerDetail = hasTracker
        ? '已偵測 ${tracker.totalEvents} 筆連線，含 ${tracker.uniqueTrackerDomains} 個獨立追蹤網域'
        : '尚未開啟 Android DNS 監控或匯入 iOS .ndjson 報告';

    final cloudParts = <String>[];
    if (cloud.metaSummary != null && !cloud.metaSummary!.isEmpty) {
      cloudParts.add('Meta');
    }
    if (cloud.googleSummary != null && !cloud.googleSummary!.isEmpty) {
      cloudParts.add('Google');
    }
    final cloudDetail = hasCloud
        ? '已離線解析：${cloudParts.join(' + ')} 個人資料檔'
        : '尚未匯入 Meta JSON 或 Google Takeout 檔案';

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          _ChecklistRow(
            moduleCode: 'A',
            title: '模組 A｜裝置訊號',
            detail: deviceDetail,
            completed: hasPassive,
            actionLabel: '前往實驗室',
            onTap: () => onNavigateTab(1),
          ),
          const Divider(height: 1),
          _ChecklistRow(
            moduleCode: 'B',
            title: '模組 B｜追蹤揭露',
            detail: trackerDetail,
            completed: hasTracker,
            actionLabel: '前往監控',
            onTap: () => onNavigateTab(2),
          ),
          const Divider(height: 1),
          _ChecklistRow(
            moduleCode: 'C',
            title: '模組 C｜巨頭資料檔',
            detail: cloudDetail,
            completed: hasCloud,
            actionLabel: '前往匯入',
            onTap: () => onNavigateTab(3),
          ),
        ],
      ),
    );
  }
}

class _DimensionSummaryCard extends StatelessWidget {
  const _DimensionSummaryCard({
    required this.dimension,
    required this.onTap,
  });

  final PricingDimensionScore dimension;
  final VoidCallback onTap;

  IconData _iconForDimension(String id) {
    switch (id) {
      case 'affluence':
        return Icons.account_balance_wallet_outlined;
      case 'urgency':
        return Icons.bolt_rounded;
      case 'exposure':
        return Icons.track_changes_rounded;
      default:
        return Icons.analytics_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = dimension.score.clamp(0, 100);
    final accent = AppTheme.riskColor(score);

    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconForDimension(dimension.id), size: 19, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      dimension.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      dimension.levelLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$score',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: score / 100.0,
                  minHeight: 7,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.moduleCode,
    required this.title,
    required this.detail,
    required this.completed,
    required this.actionLabel,
    required this.onTap,
  });

  final String moduleCode;
  final String title;
  final String detail;
  final bool completed;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeColor = AppTheme.moduleColor(moduleCode);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            completed
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 20,
            color: completed ? AppTheme.riskLow : AppTheme.textMuted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: completed ? AppTheme.textPrimary : badgeColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accentSky,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right_rounded, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
