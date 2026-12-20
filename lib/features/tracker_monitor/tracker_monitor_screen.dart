import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../core/models/models.dart';
import '../../state/app_controller.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/section_header.dart';

/// Module B — Cross-platform Tracker Disclosure combining Android DNS-only VPN monitor
/// and iOS App Privacy Report (.ndjson) importer + unified tracker analytics.
class TrackerMonitorScreen extends StatelessWidget {
  const TrackerMonitorScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final vpn = controller.vpnStatus;
    final audit = controller.trackerAudit;
    final platform =
        controller.deviceSnapshot?.passive.platform.toLowerCase() ?? 'unknown';
    final privateDnsMode =
        vpn.privateDnsMode != 'unknown'
            ? vpn.privateDnsMode
            : (controller.deviceSnapshot?.passive.privateDnsMode ?? 'unknown');
    final isPrivateDnsActive = _isPrivateDnsEnabled(privateDnsMode);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (platform == 'ios') ...[
          _buildIosPrivacyReportCard(),
          const SizedBox(height: 12),
          _buildAndroidDnsVpnCard(vpn, isPrivateDnsActive, privateDnsMode),
        ] else ...[
          _buildAndroidDnsVpnCard(vpn, isPrivateDnsActive, privateDnsMode),
          const SizedBox(height: 12),
          _buildIosPrivacyReportCard(),
        ],
        const SizedBox(height: 20),
        SectionHeader(
          title: '跨 App 追蹤器分析總覽',
          subtitle: audit != null
              ? '資料來源：${audit.sourceLabel}'
              : '啟動本機 DNS 監控或匯入 .ndjson 報告即可開始分析',
          icon: Icons.hub_outlined,
          accentColor: AppTheme.accentViolet,
        ),
        const SizedBox(height: 12),
        if (audit == null || audit.totalEvents == 0)
          _buildEmptyAnalyticsCard()
        else ...[
          _buildKpiRow(audit),
          const SizedBox(height: 18),
          if (audit.topEntities.isNotEmpty) ...[
            const SectionHeader(
              title: 'Top 追蹤母公司排行',
              subtitle: '依連線次數排序，揭露廣告歸因、指紋辨識與定價關聯',
              icon: Icons.business_outlined,
              accentColor: AppTheme.riskHigh,
            ),
            const SizedBox(height: 10),
            ...audit.topEntities.take(8).map(
              (entity) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EntityRankCard(entity: entity),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (audit.appBreakdowns.isNotEmpty) ...[
            const SectionHeader(
              title: '個別 App 追蹤歸因',
              subtitle: '檢視哪些 App 頻繁聯繫第三方追蹤網域或存取感測器',
              icon: Icons.apps_outage_rounded,
              accentColor: AppTheme.accentSky,
            ),
            const SizedBox(height: 10),
            ...audit.appBreakdowns.take(8).map(
              (app) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AppBreakdownCard(app: app),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (audit.recentDnsEvents.isNotEmpty) ...[
            const SectionHeader(
              title: '最近 DNS 查詢流水帳',
              subtitle: '已比對本機 Tracker Radar 規則庫，紅色標記為已知追蹤網域',
              icon: Icons.dns_outlined,
              accentColor: AppTheme.riskMedium,
            ),
            const SizedBox(height: 10),
            _buildRecentDnsLogCard(audit.recentDnsEvents),
          ],
        ],
      ],
    );
  }

  static bool _isPrivateDnsEnabled(String mode) {
    final m = mode.toLowerCase();
    return m == 'strict' ||
        m == 'hostname' ||
        m == 'opportunistic' ||
        m == 'auto' ||
        m == 'on';
  }

  Widget _buildAndroidDnsVpnCard(
    DnsVpnStatus vpn,
    bool isPrivateDnsActive,
    String privateDnsMode,
  ) {
    final statusColor = vpn.isRunning
        ? AppTheme.riskLow
        : (vpn.supported ? AppTheme.textMuted : AppTheme.riskMedium);
    final statusLabel = vpn.isRunning
        ? '監控中'
        : (vpn.supported ? '已停止' : 'Android 專屬');

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: vpn.isRunning
              ? AppTheme.riskLow.withValues(alpha: 0.5)
              : AppTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.vpn_lock_rounded,
                size: 20,
                color: AppTheme.accentSky,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Android 本機 DNS-only VPN 監控',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '僅攔截本機 DNS 網域查詢（不解密 HTTPS 內容、不傳送外部伺服器），即時比對本機 ${controller.trackerDomainCount} 筆追蹤器規則。',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.4,
            ),
          ),
          if (isPrivateDnsActive) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.riskMedium.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.riskMedium.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: AppTheme.riskMedium,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '偵測到系統「私人 DNS」開啟中（模式：$privateDnsMode）',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.riskMedium,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '私人 DNS (DoT) 會繞過本機 UDP:53 監控，導致追蹤網域無法被完整記錄。建議測試期間暫時將其切為「關閉」。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => controller.openPrivateDnsSettings(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.riskMedium,
                      side: BorderSide(
                        color: AppTheme.riskMedium.withValues(alpha: 0.6),
                      ),
                    ),
                    icon: const Icon(Icons.settings_ethernet_rounded, size: 16),
                    label: const Text('前往網路設定'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: vpn.isRunning
                    ? () => controller.stopDnsVpn()
                    : () => controller.startDnsVpn(),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      vpn.isRunning ? AppTheme.riskHigh : AppTheme.accentSky,
                  foregroundColor:
                      vpn.isRunning ? Colors.white : const Color(0xFF04131E),
                ),
                icon: Icon(
                  vpn.isRunning ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  size: 18,
                ),
                label: Text(vpn.isRunning ? '停止 DNS 監控' : '開啟本機 DNS 監控'),
              ),
              OutlinedButton.icon(
                onPressed: () => controller.clearDnsHistory(),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: const Text('清空紀錄'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIosPrivacyReportCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.apple_rounded,
                size: 20,
                color: AppTheme.accentViolet,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'iOS App 隱私權報告 (.ndjson)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppTheme.background.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '取得步驟（無需 VPN、完整涵蓋 7 天紀錄）：',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '設定 → 隱私權與安全性 → App 隱私權報告 → 捲動至底部「輸出 App 隱私權報告」，選擇存檔或直接分享至 Know My Price。',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: controller.isImportingFile
                  ? null
                  : () => controller.importFileFromPicker(),
              icon: controller.isImportingFile
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('匯入 .ndjson 隱私權報告（支援雙平台測試）'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyAnalyticsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.radar_rounded,
            size: 36,
            color: AppTheme.textMuted,
          ),
          const SizedBox(height: 10),
          const Text(
            '尚無追蹤連線紀錄',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '開啟本機 DNS 監控、匯入 iOS .ndjson 報告，或先切換至「示範模式」預覽追蹤母公司與 App 歸因分析。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: AppTheme.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => controller.toggleDemoMode(true),
            icon: const Icon(Icons.science_rounded, size: 17),
            label: const Text('開啟示範模式預覽'),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(TrackerAuditResult audit) {
    final pct = (audit.trackerRatio * 100).round();
    final ratioColor = AppTheme.riskColor(pct);

    return Row(
      children: [
        Expanded(
          child: _KpiBox(
            label: '總連線數',
            value: '${audit.totalEvents}',
            color: AppTheme.accentSky,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiBox(
            label: '追蹤器佔比',
            value: '$pct%',
            color: ratioColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiBox(
            label: '獨立追蹤網域',
            value: '${audit.uniqueTrackerDomains}',
            color: AppTheme.accentViolet,
          ),
        ),
      ],
    );
  }

  Widget _buildRecentDnsLogCard(List<DnsQueryEvent> events) {
    final timeFmt = DateFormat('HH:mm:ss');
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < events.take(25).length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _DnsLogRow(event: events[i], timeFmt: timeFmt),
          ],
        ],
      ),
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _EntityRankCard extends StatelessWidget {
  const _EntityRankCard({required this.entity});

  final EntityHitSummary entity;

  @override
  Widget build(BuildContext context) {
    final fpColor = entity.maxFingerprintingScore >= 3
        ? AppTheme.riskHigh
        : (entity.maxFingerprintingScore == 2
              ? AppTheme.riskMedium
              : AppTheme.riskLow);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entity.entity,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Text(
                '${entity.totalHits} 次 · ${entity.uniqueDomains} 網域',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentSky,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: fpColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: fpColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  '指紋風險 ${entity.maxFingerprintingScore}/3',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fpColor,
                  ),
                ),
              ),
              ...entity.categories.take(4).map(
                (cat) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Text(
                    cat,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (entity.pricingRelevance.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              entity.pricingRelevance,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
          ],
          if (entity.associatedApps.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '關聯 App：${entity.associatedApps.take(5).join("、")}',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _AppBreakdownCard extends StatelessWidget {
  const _AppBreakdownCard({required this.app});

  final AppTrackerBreakdown app;

  @override
  Widget build(BuildContext context) {
    final ratio = app.totalNetworkHits == 0
        ? 0.0
        : (app.trackerHits / app.totalNetworkHits).clamp(0.0, 1.0);
    final accent = AppTheme.riskColor((ratio * 100).round());

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  app.appIdentifier,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${app.trackerHits}/${app.totalNetworkHits} 追蹤',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: AppTheme.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          if (app.trackerEntities.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: app.trackerEntities.take(5).map(
                (e) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    e,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ).toList(),
            ),
          ],
          if (app.sensorAccessCounts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '隱私感測器存取：${app.sensorAccessCounts.entries.map((e) => "${e.key} ×${e.value}").join(" · ")}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.riskMedium,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DnsLogRow extends StatelessWidget {
  const _DnsLogRow({
    required this.event,
    required this.timeFmt,
  });

  final DnsQueryEvent event;
  final DateFormat timeFmt;

  @override
  Widget build(BuildContext context) {
    final isTracker = event.isTracker;
    final dt = DateTime.fromMillisecondsSinceEpoch(event.timestampMs);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 4),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isTracker ? AppTheme.riskHigh : AppTheme.riskLow,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.domain,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    fontWeight: isTracker ? FontWeight.w700 : FontWeight.w500,
                    color: isTracker ? AppTheme.riskHigh : AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${timeFmt.format(dt)} · ${event.queryType}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    if (event.foregroundAppHint != null &&
                        event.foregroundAppHint!.isNotEmpty)
                      Text(
                        '前景：${event.foregroundAppHint}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.accentSky,
                        ),
                      ),
                    if (isTracker)
                      Text(
                        '追蹤母公司：${event.trackerInfo!.entity}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.riskHigh,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
