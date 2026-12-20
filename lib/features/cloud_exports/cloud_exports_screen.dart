import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../../state/app_controller.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/section_header.dart';

/// Module C — Local-first Meta & Google Takeout importer and analytics screen.
class CloudExportsScreen extends StatelessWidget {
  const CloudExportsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final profile = controller.cloudProfile;
    final meta = profile.metaSummary;
    final google = profile.googleSummary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildOfflinePromiseCard(),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: controller.isImportingFile
                ? null
                : () => controller.importFileFromPicker(),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            ),
            icon: controller.isImportingFile
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF04131E),
                    ),
                  )
                : const Icon(Icons.folder_zip_outlined, size: 20),
            label: const Text('匯入 Meta JSON / Google Takeout / ZIP'),
          ),
        ),
        const SizedBox(height: 12),
        _buildDownloadTutorialTile(),
        const SizedBox(height: 20),
        if (!profile.hasAnyData)
          _buildEmptyCloudState()
        else ...[
          if (meta != null && !meta.isEmpty) ...[
            const SectionHeader(
              title: 'Meta (FB / IG) 演算法檔案解析',
              subtitle: '揭露廣告興趣分類、外部商家回傳事件與掌握你名單的廣告商',
              icon: Icons.campaign_outlined,
              accentColor: AppTheme.accentSky,
            ),
            const SizedBox(height: 10),
            _buildMetaResultCard(meta),
            const SizedBox(height: 20),
          ],
          if (google != null && !google.isEmpty) ...[
            const SectionHeader(
              title: 'Google Takeout 行為作息解析',
              subtitle: '高消費意圖搜尋詞、24 小時活躍作息分佈與常駐地點估計',
              icon: Icons.travel_explore_rounded,
              accentColor: AppTheme.riskMedium,
            ),
            const SizedBox(height: 10),
            _buildGoogleResultCard(google),
          ],
        ],
      ],
    );
  }

  Widget _buildOfflinePromiseCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.riskLow.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.riskLow.withValues(alpha: 0.4)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 22,
            color: AppTheme.riskLow,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '100% 本機離線解析承諾',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.riskLow,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '所有 Meta JSON、Google Takeout 與 ZIP 壓縮檔皆直接在手機記憶體中離線解壓與統計，絕不連網、絕不上傳任何位元組至雲端。',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadTutorialTile() {
    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: ThemeData.dark().copyWith(dividerColor: Colors.transparent),
        child: const ExpansionTile(
          tilePadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Icon(
            Icons.help_outline_rounded,
            color: AppTheme.accentSky,
            size: 20,
          ),
          title: Text(
            '如何下載自己的 Meta / Google 檔案？',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1. Meta (Facebook / Instagram)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentSky,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '帳號管理中心 → 你的資訊和權限 → 下載你的資訊 → 格式選「JSON」，勾選「廣告主題／興趣」、「Facebook 站外動態 (Off-Meta Activity)」與「使用你資訊的廣告商」，下載後直接匯入 ZIP 或 JSON。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: 10),
                  Text(
                    '2. Google Takeout',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.riskMedium,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '前往 takeout.google.com → 僅勾選「我的活動紀錄（格式改 JSON）」與「時間軸／定位紀錄（JSON）」→ 下載後直接匯入 ZIP 或 MyActivity.json。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCloudState() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 36,
            color: AppTheme.textMuted,
          ),
          const SizedBox(height: 10),
          const Text(
            '尚未匯入巨頭個人資料檔',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '匯入你從 Meta 或 Google 下載的 JSON / ZIP 檔，即可看清平台對你貼上的消費興趣標籤與跨站追蹤清單；也可先開啟示範模式預覽效果。',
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

  Widget _buildMetaResultCard(MetaExportSummary meta) {
    final maxCompanyEvents = meta.offMetaCompanies.isEmpty
        ? 1
        : meta.offMetaCompanies
              .map((c) => c.eventCount)
              .reduce(math.max)
              .clamp(1, 1000000);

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
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: '廣告興趣標籤',
                  value: '${meta.adInterests.length}',
                  color: AppTheme.accentSky,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: '站外回傳事件',
                  value: '${meta.totalOffMetaEvents}',
                  color: AppTheme.riskHigh,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: '握有名單廣告商',
                  value: '${meta.customAudienceAdvertisers.length}',
                  color: AppTheme.riskMedium,
                ),
              ),
            ],
          ),
          if (meta.adInterests.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              '廣告興趣標籤雲',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                ...meta.adInterests.take(24).map(
                  (tag) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accentSky.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppTheme.accentSky.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                if (meta.adInterests.length > 24)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '+${meta.adInterests.length - 24} 更多',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (meta.offMetaCompanies.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              '外部商家回傳排行（Off-Meta Activity）',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            ...meta.offMetaCompanies.take(8).map((company) {
              final ratio = (company.eventCount / maxCompanyEvents).clamp(
                0.08,
                1.0,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            company.companyName,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${company.eventCount} 筆回傳',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.riskHigh,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceElevated,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppTheme.riskHigh,
                        ),
                      ),
                    ),
                    if (company.eventTypes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '事件類型：${company.eventTypes.take(4).join(", ")}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
          if (meta.customAudienceAdvertisers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '握有你聯絡名單的廣告商（共 ${meta.customAudienceAdvertisers.length} 家）',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...meta.customAudienceAdvertisers.take(15).map(
                  (adv) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Text(
                      adv,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
                if (meta.customAudienceAdvertisers.length > 15)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '+${meta.customAudienceAdvertisers.length - 15} 家',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textMuted,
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

  Widget _buildGoogleResultCard(GoogleTakeoutSummary google) {
    final sortedKeywords = google.topSearchKeywords.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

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
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: '活動紀錄數',
                  value: '${google.totalActivityRecords}',
                  color: AppTheme.accentSky,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: '定位點數',
                  value: '${google.locationPointCount}',
                  color: AppTheme.accentViolet,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: '常駐地點估計',
                  value: '${google.estimatedUniquePlaces}',
                  color: AppTheme.riskMedium,
                ),
              ),
            ],
          ),
          if (google.shoppingAndTravelSignals.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              '高消費意圖訊號（旅遊／購物／金融）',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            ...google.shoppingAndTravelSignals.take(6).map(
              (sig) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.local_offer_outlined,
                        size: 15,
                        color: AppTheme.riskMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sig,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (sortedKeywords.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '熱門高頻搜尋關鍵字',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: sortedKeywords.take(12).map(
                (entry) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.riskMedium.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppTheme.riskMedium.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    '${entry.key} (${entry.value})',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ).toList(),
            ),
          ],
          if (google.activeHourHistogram.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Row(
              children: [
                Expanded(
                  child: Text(
                    '24 小時活躍作息分佈',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '紅橘＝深夜高衝動時段',
                  style: TextStyle(fontSize: 11, color: AppTheme.riskMedium),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _HourlyHistogramChart(histogram: google.activeHourHistogram),
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _HourlyHistogramChart extends StatelessWidget {
  const _HourlyHistogramChart({required this.histogram});

  final Map<int, int> histogram;

  @override
  Widget build(BuildContext context) {
    final maxCount = histogram.values.isEmpty
        ? 1
        : histogram.values.reduce(math.max).clamp(1, 1000000);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 88,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(24, (hour) {
                final count = histogram[hour] ?? 0;
                final factor = (count / maxCount).clamp(0.0, 1.0);
                final isLateNight = hour >= 22 || hour <= 2;
                final barColor = count == 0
                    ? AppTheme.surfaceElevated
                    : (isLateNight ? AppTheme.riskHigh : AppTheme.accentSky);

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Tooltip(
                      message: '$hour:00 — $count 筆活動',
                      child: FractionallySizedBox(
                        alignment: Alignment.bottomCenter,
                        heightFactor: count == 0 ? 0.06 : math.max(0.1, factor),
                        child: Container(
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('00h', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
              Text('06h', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
              Text('12h', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
              Text('18h', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
              Text('23h', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
            ],
          ),
        ],
      ),
    );
  }
}
