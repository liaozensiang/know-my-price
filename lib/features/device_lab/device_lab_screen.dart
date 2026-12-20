import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models/models.dart';
import '../../state/app_controller.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/section_header.dart';

/// Module A — Device Signal Lab showing Level 0 zero-permission fingerprint & signals,
/// opt-in IP geo demo, and Level 1 permission-gated signals.
class DeviceLabScreen extends StatelessWidget {
  const DeviceLabScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final snapshot = controller.deviceSnapshot;
    final fingerprint = controller.deviceFingerprint;

    if (snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              const Text(
                '正在讀取本機裝置訊號...',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => controller.refreshDeviceSignals(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('立即掃描'),
              ),
            ],
          ),
        ),
      );
    }

    final passive = snapshot.passive;
    final active = snapshot.active;
    final ipGeo = snapshot.ipGeo;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildFingerprintCard(context, fingerprint),
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Level 0｜零權限暴露區',
          subtitle: '任何 App 或網頁完全不需要你點「允許」，都能立刻讀到這些特徵',
          icon: Icons.visibility_outlined,
          accentColor: AppTheme.accentSky,
          trailing: IconButton(
            tooltip: '重新掃描訊號',
            onPressed: controller.isRefreshingSignals
                ? null
                : () => controller.refreshDeviceSignals(),
            icon: controller.isRefreshingSignals
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 10),
        _buildLevel0SignalsCard(passive),
        const SizedBox(height: 16),
        _buildOptionalIpGeoCard(ipGeo),
        const SizedBox(height: 22),
        const SectionHeader(
          title: 'Level 1｜授權進階區',
          subtitle: '僅在你明確同意系統權限後讀取，用於展示更深層的消費情境推論',
          icon: Icons.admin_panel_settings_outlined,
          accentColor: AppTheme.accentViolet,
        ),
        const SizedBox(height: 10),
        _buildLocationCard(active),
        const SizedBox(height: 12),
        _buildAndroidAppIntelligenceCard(passive, active),
      ],
    );
  }

  Widget _buildFingerprintCard(
    BuildContext context,
    DeviceFingerprintResult? fingerprint,
  ) {
    final hash = fingerprint?.sha256Hash ?? '尚未計算';
    final entropy = fingerprint?.estimatedEntropyBits ?? 0.0;
    final tier = fingerprint?.uniquenessTier ?? '計算中';
    final tierColor = entropy >= 16
        ? AppTheme.riskHigh
        : (entropy >= 10 ? AppTheme.riskMedium : AppTheme.riskLow);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.surfaceElevated, AppTheme.surface],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.accentSky.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.fingerprint_rounded,
                color: AppTheme.accentSky,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'SHA-256 裝置指紋',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tierColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  tier,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tierColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.riskMedium.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.riskMedium.withValues(alpha: 0.4),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppTheme.riskMedium,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '未點任何「允許」就已算出！即使開啟無痕模式或拒絕追蹤，裝置軟硬體組合仍具高度可辨識性。',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.riskMedium,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    hash,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: AppTheme.accentSky,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: '複製指紋雜湊',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: hash));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已複製 SHA-256 裝置指紋')),
                    );
                  },
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _MiniMetricPill(
                label: '預估資訊熵',
                value: '${entropy.toStringAsFixed(1)} bits',
                color: tierColor,
              ),
              _MiniMetricPill(
                label: '組合特徵數',
                value: '${fingerprint?.contributingSignals.length ?? 0} 項',
                color: AppTheme.accentSky,
              ),
              _MiniMetricPill(
                label: '理論分辨空間',
                value: '約 1 / ${1 << entropy.round().clamp(1, 24)}',
                color: AppTheme.accentIndigo,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLevel0SignalsCard(PassiveDeviceSignals p) {
    final batteryStr = p.batteryLevel >= 0
        ? '${p.batteryLevel}%（${p.isCharging ? "充電中" : "未充電"}${p.isLowPowerMode ? " · 低耗電模式" : ""}）'
        : '未知';
    final networkStr =
        '${_formatNetworkType(p.networkType)}${p.carrierName != null && p.carrierName!.isNotEmpty ? " · ${p.carrierName}" : ""}';
    final screenStr =
        '${p.screenWidthPx}×${p.screenHeightPx}px · ${p.devicePixelRatio.toStringAsFixed(1)}x · 字體 ${p.fontScale.toStringAsFixed(2)}x · ${p.isDarkMode ? "深色" : "淺色"}';
    final offsetHours = p.timezoneOffsetMinutes / 60.0;
    final offsetSign = offsetHours >= 0 ? '+' : '';
    final localeStr =
        '${p.locale} · ${p.timezone} (UTC$offsetSign${offsetHours.toStringAsFixed(offsetHours % 1 == 0 ? 0 : 1)})';
    final memParts = <String>[];
    if (p.totalMemoryMb != null) {
      memParts.add(
        'RAM ${(p.totalMemoryMb! / 1024.0).toStringAsFixed(1)} GB',
      );
    }
    if (p.totalStorageGb != null) {
      final freeText =
          p.freeStorageGb != null ? '（剩餘 ${p.freeStorageGb} GB）' : '';
      memParts.add('儲存 ${p.totalStorageGb} GB$freeText');
    }
    final memStr = memParts.isEmpty ? '系統未公開' : memParts.join(' · ');

    final rows = [
      _SignalRowData(
        icon: Icons.phone_android_rounded,
        label: '機型與系統',
        value: '${p.manufacturer} ${p.model} (${p.modelIdentifier})\n${p.osVersion}',
        pricingTag: '消費力階級',
        tagColor: AppTheme.accentSky,
      ),
      _SignalRowData(
        icon: Icons.battery_charging_full_rounded,
        label: '電量與充電',
        value: batteryStr,
        pricingTag: '低電量急迫加價',
        tagColor: p.batteryLevel >= 0 && p.batteryLevel <= 20 && !p.isCharging
            ? AppTheme.riskHigh
            : AppTheme.riskMedium,
      ),
      _SignalRowData(
        icon: Icons.signal_cellular_alt_rounded,
        label: '網路與電信商',
        value: networkStr,
        pricingTag: '行動外出情境',
        tagColor: AppTheme.accentIndigo,
      ),
      _SignalRowData(
        icon: Icons.aspect_ratio_rounded,
        label: '螢幕與字體',
        value: screenStr,
        pricingTag: '高獨特性指紋',
        tagColor: AppTheme.accentViolet,
      ),
      _SignalRowData(
        icon: Icons.language_rounded,
        label: '語系與時區',
        value: localeStr,
        pricingTag: '地區購買力／跨區',
        tagColor: AppTheme.accentSky,
      ),
      _SignalRowData(
        icon: Icons.memory_rounded,
        label: '記憶體與儲存',
        value: memStr,
        pricingTag: '旗艦頂配辨識',
        tagColor: AppTheme.riskMedium,
      ),
      _SignalRowData(
        icon: Icons.directions_run_rounded,
        label: '動作感測器',
        value: p.motionState.labelZh,
        pricingTag: '移動／通勤急迫',
        tagColor: p.motionState == MotionState.inVehicle
            ? AppTheme.riskHigh
            : AppTheme.riskLow,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _SignalListTile(data: rows[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildOptionalIpGeoCard(IpGeoEstimate? ipGeo) {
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
          const Row(
            children: [
              Icon(Icons.public_rounded, size: 18, color: AppTheme.riskMedium),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '選用連網示範：IP 地理位置推估',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '平常 App 預設 100% 離線不送出封包。點擊下方按鈕可示範網站如何僅憑 IP 就知道你所在城市與電信商，並據此實施地區差價。',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: controller.isFetchingIpGeo
                  ? null
                  : () => controller.fetchOptionalIpGeo(),
              icon: controller.isFetchingIpGeo
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_find_rounded, size: 18),
              label: const Text('示範：查詢 IP 大致地區（僅此鍵會連網）'),
            ),
          ),
          if (ipGeo != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'IP 位址：${ipGeo.ip}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: AppTheme.accentSky,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '推估地區：${[ipGeo.city, ipGeo.region, ipGeo.country].where((e) => e != null && e.isNotEmpty).join(" · ")}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (ipGeo.isp != null && ipGeo.isp!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      '電信商 / ASN：${ipGeo.isp}${ipGeo.org != null ? " (${ipGeo.org})" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationCard(ActiveDeviceSignals? active) {
    final granted = active?.locationPermissionGranted ?? false;
    final hasCoords = active?.latitude != null && active?.longitude != null;
    final speedKmh = active?.speedMetersPerSec != null
        ? (active!.speedMetersPerSec! * 3.6).clamp(0, 999)
        : null;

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
              const Icon(
                Icons.my_location_rounded,
                size: 18,
                color: AppTheme.accentSky,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'GPS 定位與移動速度',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              _StatusBadge(
                label: granted ? '已授權' : '未授權',
                color: granted ? AppTheme.riskLow : AppTheme.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (hasCoords) ...[
            Text(
              '座標：${active!.latitude!.toStringAsFixed(5)}, ${active.longitude!.toStringAsFixed(5)}'
              '${active.locationAccuracyMeters != null ? "（誤差 ±${active.locationAccuracyMeters!.toStringAsFixed(0)}m）" : ""}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: AppTheme.accentSky,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              speedKmh != null
                  ? '即時移動速度：${speedKmh.toStringAsFixed(1)} km/h（${active.speedMetersPerSec!.toStringAsFixed(1)} m/s）'
                  : '即時移動速度：靜止或無法取得',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ] else
            const Text(
              '尚未取得精準座標。機場、高消費商圈或高速移動情境常是叫車與旅宿動態加價的重要特徵。',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textMuted,
                height: 1.4,
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: controller.isRefreshingSignals
                  ? null
                  : () => controller.refreshDeviceSignals(
                      requestActivePermissions: true,
                    ),
              icon: const Icon(Icons.location_searching_rounded, size: 18),
              label: Text(granted ? '重新讀取定位與速度' : '授權並讀取定位訊號'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAndroidAppIntelligenceCard(
    PassiveDeviceSignals passive,
    ActiveDeviceSignals? active,
  ) {
    final isAndroid = passive.platform.toLowerCase() == 'android';
    final usageGranted = active?.usageStatsGranted ?? false;
    final installedApps = active?.installedApps ?? const <InstalledAppSummary>[];
    final recentUsage = active?.recentUsage ?? const <AppUsageSummary>[];

    if (!isAndroid) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.accentSky),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                '已安裝消費類 App 清單與 24 小時使用紀錄為 Android 專屬能力；在 iOS 上請前往「追蹤」分頁匯入系統「App 隱私權報告 (.ndjson)」取得更精準的跨 App 行為歸因。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Group installed apps by category
    final categoryCounts = <String, int>{};
    for (final app in installedApps) {
      categoryCounts[app.category] = (categoryCounts[app.category] ?? 0) + 1;
    }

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
              const Icon(
                Icons.apps_rounded,
                size: 18,
                color: AppTheme.accentViolet,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Android 消費 App 與活躍使用紀錄',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              _StatusBadge(
                label: usageGranted ? '已授權' : '未授權',
                color: usageGranted ? AppTheme.riskLow : AppTheme.riskMedium,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '透過 Android 使用情況存取權，可檢視近 24 小時在電商、旅遊、叫車與金融 App 的活躍程度（僅供本機剖析）。',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => controller.openUsageStatsSettings(),
              icon: const Icon(Icons.settings_applications_outlined, size: 18),
              label: const Text('開啟使用情況存取權'),
            ),
          ),
          if (categoryCounts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '已偵測消費類 App 分類（共 ${installedApps.length} 個）',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categoryCounts.entries
                  .map(
                    (e) => Chip(
                      label: Text(
                        '${_formatAppCategory(e.key)} ×${e.value}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (recentUsage.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '過去 24 小時活躍 App',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            ...recentUsage.take(6).map((usage) {
              final mins = (usage.totalForegroundMs / 60000).round();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              usage.appName.isNotEmpty
                                  ? usage.appName
                                  : usage.packageName,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              usage.packageName,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textMuted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '使用 $mins 分鐘',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.accentSky,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  static String _formatNetworkType(String raw) {
    switch (raw.toLowerCase()) {
      case 'wifi':
        return 'Wi-Fi';
      case 'cellular_5g':
        return '5G 行動網路';
      case 'cellular_4g':
        return '4G LTE 行動網路';
      case 'cellular':
        return '行動網路';
      case 'none':
        return '無網路';
      default:
        return raw;
    }
  }

  static String _formatAppCategory(String raw) {
    switch (raw) {
      case 'travel_transport':
        return '旅遊與交通';
      case 'finance':
        return '金融與銀行';
      case 'shopping':
        return '電商購物';
      case 'food_delivery':
        return '外送餐飲';
      case 'luxury_lifestyle':
        return '精品生活';
      case 'social':
        return '社群媒體';
      default:
        return raw;
    }
  }
}

class _SignalRowData {
  const _SignalRowData({
    required this.icon,
    required this.label,
    required this.value,
    required this.pricingTag,
    required this.tagColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final String pricingTag;
  final Color tagColor;
}

class _SignalListTile extends StatelessWidget {
  const _SignalListTile({required this.data});

  final _SignalRowData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(data.icon, size: 18, color: AppTheme.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      data.label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: data.tagColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: data.tagColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        data.pricingTag,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: data.tagColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  data.value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                    height: 1.4,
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

class _MiniMetricPill extends StatelessWidget {
  const _MiniMetricPill({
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
