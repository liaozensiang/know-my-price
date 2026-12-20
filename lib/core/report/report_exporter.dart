import '../contracts/service_contracts.dart';
import '../models/models.dart';

/// Generates readable Traditional Chinese Markdown and offline self-contained
/// single-file HTML5 dynamic pricing audit reports.
class DefaultReportExporter implements ReportExporter {
  const DefaultReportExporter();

  @override
  String toMarkdown(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  }) {
    final buf = StringBuffer();
    final generatedAt = _formatTimestamp(report.generatedAtMs);

    buf.writeln('# Know My Price — 動態定價個人畫像稽核報告');
    buf.writeln();
    if (report.isDemoData) {
      buf.writeln('> **[展示資料模式]** 本報告包含模擬示範資料，僅供功能體驗與風險解讀參考。');
      buf.writeln();
    }
    buf.writeln('- **報告產出時間**：$generatedAt');
    buf.writeln('- **綜合動態定價風險分數**：**${report.overallRiskScore} / 100**');
    buf.writeln('- **演算法眼中的用戶畫像**：**${report.personaHeadline}**');
    buf.writeln();

    // Executive summary
    buf.writeln('## 1. 總覽摘要');
    buf.writeln();
    buf.writeln(report.personaNarrative);
    buf.writeln();
    buf.writeln('| 評估維度 | 分數（0–100） | 風險等級 | 摘要 |');
    buf.writeln('| :--- | :---: | :---: | :--- |');
    for (final dim in report.dimensions) {
      buf.writeln(
        '| ${_escMd(dim.title)} | **${dim.score}** | ${_escMd(dim.levelLabel)} | ${_escMd(dim.summary)} |',
      );
    }
    buf.writeln();

    // Device fingerprint
    buf.writeln('## 2. 零權限裝置指紋與資訊熵');
    buf.writeln();
    final fp = report.fingerprint;
    buf.writeln('- **SHA-256 裝置指紋雜湊**：`${fp.sha256Hash}`');
    buf.writeln(
      '- **估算資訊熵**：**${fp.estimatedEntropyBits.toStringAsFixed(1)} bits**',
    );
    buf.writeln('- **獨特性分級**：${fp.uniquenessTier}');
    if (device != null) {
      final p = device.passive;
      buf.writeln(
        '- **即時環境快照**：電量 ${p.batteryLevel >= 0 ? '${p.batteryLevel}%' : '未知'}${p.isCharging ? '（充電中）' : '（未充電）'} · 網路 ${p.networkType} · 移動狀態 ${p.motionState.labelZh}',
      );
      if (device.ipGeo != null) {
        final geo = device.ipGeo!;
        final loc = [
          if (geo.city != null && geo.city!.isNotEmpty) geo.city!,
          if (geo.region != null && geo.region!.isNotEmpty) geo.region!,
          if (geo.country != null && geo.country!.isNotEmpty) geo.country!,
        ].join(', ');
        buf.writeln(
          '- **IP 地理推估**：${loc.isNotEmpty ? loc : geo.ip}${geo.isp != null ? '（ISP：${geo.isp}）' : ''}',
        );
      }
    }
    buf.writeln();
    buf.writeln('| 指紋特徵欄位 | 觀測值 |');
    buf.writeln('| :--- | :--- |');
    fp.contributingSignals.forEach((key, value) {
      buf.writeln('| `${_escMd(key)}` | ${_escMd(value)} |');
    });
    buf.writeln();

    // Three dimensions + evidence tables
    buf.writeln('## 3. 三大維度拆解與透明證據');
    buf.writeln();
    for (final dim in report.dimensions) {
      buf.writeln('### ${dim.title}（${dim.score} / 100 · ${dim.levelLabel}）');
      buf.writeln();
      buf.writeln(dim.summary);
      buf.writeln();
      if (dim.evidences.isEmpty) {
        buf.writeln('_此維度尚無額外證據項目。_');
      } else {
        buf.writeln('| 來源 | 觀測訊號 | 實際數值 | 分數影響 | 動態定價演算法解讀 |');
        buf.writeln('| :---: | :--- | :--- | :---: | :--- |');
        for (final ev in dim.evidences) {
          final sign = ev.impactPoints > 0 ? '+${ev.impactPoints}' : '${ev.impactPoints}';
          buf.writeln(
            '| 模組 ${_escMd(ev.sourceModule)} | ${_escMd(ev.signalName)} | ${_escMd(ev.observedValue)} | **$sign** | ${_escMd(ev.pricingInterpretation)} |',
          );
        }
      }
      buf.writeln();
    }

    // Module B: Top tracking entities
    buf.writeln('## 4. 網路追蹤實體稽核（模組 B）');
    buf.writeln();
    if (trackerAudit == null || trackerAudit.totalEvents == 0) {
      buf.writeln('_尚未匯入或擷取網路追蹤資料（Android DNS 監測或 iOS App 隱私權報告）。_');
      buf.writeln();
    } else {
      final ratioPct = (trackerAudit.trackerRatio * 100).toStringAsFixed(1);
      buf.writeln('- **資料來源**：${trackerAudit.sourceLabel}');
      buf.writeln('- **總連線／查詢事件數**：${trackerAudit.totalEvents}');
      buf.writeln(
        '- **命中追蹤器事件數**：${trackerAudit.trackerEvents}（佔比 **$ratioPct%**）',
      );
      buf.writeln('- **獨立追蹤網域數**：${trackerAudit.uniqueTrackerDomains}');
      buf.writeln();

      if (trackerAudit.topEntities.isNotEmpty) {
        buf.writeln('### 主要追蹤實體排行');
        buf.writeln();
        buf.writeln('| 追蹤實體 | 命中次數 | 獨立網域 | 指紋風險（0–3） | 類別 | 定價關聯說明 |');
        buf.writeln('| :--- | :---: | :---: | :---: | :--- | :--- |');
        for (final entity in trackerAudit.topEntities) {
          buf.writeln(
            '| ${_escMd(entity.entity)} | ${entity.totalHits} | ${entity.uniqueDomains} | ${entity.maxFingerprintingScore} | ${_escMd(entity.categories.join(', '))} | ${_escMd(entity.pricingRelevance)} |',
          );
        }
        buf.writeln();
      }

      if (trackerAudit.appBreakdowns.isNotEmpty) {
        buf.writeln('### App 追蹤連線分布');
        buf.writeln();
        buf.writeln('| App 識別碼 | 總連線數 | 追蹤連線數 | 關聯追蹤實體 |');
        buf.writeln('| :--- | :---: | :---: | :--- |');
        for (final app in trackerAudit.appBreakdowns) {
          buf.writeln(
            '| `${_escMd(app.appIdentifier)}` | ${app.totalNetworkHits} | ${app.trackerHits} | ${_escMd(app.trackerEntities.join('、'))} |',
          );
        }
        buf.writeln();
      }
    }

    // Module C: Cloud export highlights
    buf.writeln('## 5. 雲端資料匯出亮點（模組 C）');
    buf.writeln();
    if (cloudProfile == null || !cloudProfile.hasAnyData) {
      buf.writeln('_尚未匯入 Meta（FB／IG）或 Google Takeout 本機資料封存檔。_');
      buf.writeln();
    } else {
      final meta = cloudProfile.metaSummary;
      if (meta != null && !meta.isEmpty) {
        buf.writeln('### Meta（Facebook / Instagram）資料匯出');
        buf.writeln();
        buf.writeln('- **推論廣告興趣標籤**：${meta.adInterests.length} 項');
        if (meta.adInterests.isNotEmpty) {
          buf.writeln('  - 代表標籤：${meta.adInterests.take(12).join('、')}');
        }
        buf.writeln(
          '- **Off-Meta 外部回傳企業**：${meta.offMetaCompanies.length} 家（累計 ${meta.totalOffMetaEvents} 筆事件）',
        );
        buf.writeln(
          '- **持有雜湊個資之自訂受眾廣告主**：${meta.customAudienceAdvertisers.length} 家',
        );
        if (meta.customAudienceAdvertisers.isNotEmpty) {
          buf.writeln(
            '  - 名單摘要：${meta.customAudienceAdvertisers.take(10).join('、')}',
          );
        }
        buf.writeln();
        if (meta.offMetaCompanies.isNotEmpty) {
          buf.writeln('| 外部回傳企業 | 事件次數 | 回傳行為類型 |');
          buf.writeln('| :--- | :---: | :--- |');
          for (final company in meta.offMetaCompanies) {
            buf.writeln(
              '| ${_escMd(company.companyName)} | ${company.eventCount} | ${_escMd(company.eventTypes.join(', '))} |',
            );
          }
          buf.writeln();
        }
      }

      final google = cloudProfile.googleSummary;
      if (google != null && !google.isEmpty) {
        buf.writeln('### Google Takeout 搜尋與定位摘要');
        buf.writeln();
        buf.writeln('- **搜尋與活動紀錄數**：${google.totalActivityRecords} 筆');
        buf.writeln(
          '- **定位紀錄點數**：${google.locationPointCount} 點（推估約 ${google.estimatedUniquePlaces} 個常去地點）',
        );
        if (google.shoppingAndTravelSignals.isNotEmpty) {
          buf.writeln(
            '- **高意圖購物／旅遊訊號**：${google.shoppingAndTravelSignals.join('、')}',
          );
        }
        if (google.topSearchKeywords.isNotEmpty) {
          final topKw = google.topSearchKeywords.entries
              .take(8)
              .map((e) => '${e.key}（${e.value}）')
              .join('、');
          buf.writeln('- **高頻搜尋關鍵字**：$topKw');
        }
        buf.writeln();
      }
    }

    // Countermeasures
    buf.writeln('## 6. 個人化防護與抗動態定價建議');
    buf.writeln();
    for (int i = 0; i < report.actionableTips.length; i++) {
      buf.writeln('${i + 1}. ${report.actionableTips[i]}');
    }
    buf.writeln();
    buf.writeln('---');
    buf.writeln(
      '_隱私聲明：Know My Price 採本機優先（Local-First）架構，所有裝置指紋、DNS 紀錄與雲端匯出分析均於您的裝置端完成，不會上傳至任何第三方伺服器。_',
    );

    return buf.toString();
  }

  @override
  String toHtml(
    DynamicPricingReport report, {
    DeviceSnapshot? device,
    TrackerAuditResult? trackerAudit,
    CloudProfileResult? cloudProfile,
  }) {
    final generatedAt = _formatTimestamp(report.generatedAtMs);
    final riskColor = _scoreColor(report.overallRiskScore);
    final buf = StringBuffer();

    buf.writeln('<!DOCTYPE html>');
    buf.writeln('<html lang="zh-Hant">');
    buf.writeln('<head>');
    buf.writeln('<meta charset="UTF-8">');
    buf.writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1.0">',
    );
    buf.writeln('<title>Know My Price — 動態定價個人畫像稽核報告</title>');
    buf.writeln('<style>');
    buf.writeln(_inlineCss);
    buf.writeln('</style>');
    buf.writeln('</head>');
    buf.writeln('<body>');
    buf.writeln('<div class="container">');

    // Header / Hero card
    buf.writeln('<header class="hero card">');
    buf.writeln('<div class="hero-top">');
    buf.writeln('<div>');
    buf.writeln('<div class="eyebrow">KNOW MY PRICE · LOCAL-FIRST AUDIT REPORT</div>');
    buf.writeln('<h1>動態定價個人畫像稽核報告</h1>');
    buf.writeln('<p class="meta">產出時間：${_escHtml(generatedAt)}</p>');
    if (report.isDemoData) {
      buf.writeln('<span class="badge badge-demo">展示資料模式（Demo Data）</span>');
    }
    buf.writeln('</div>');
    buf.writeln('<div class="score-ring" style="--accent: $riskColor;">');
    buf.writeln('<span class="score-num">${report.overallRiskScore}</span>');
    buf.writeln('<span class="score-label">綜合風險 / 100</span>');
    buf.writeln('</div>');
    buf.writeln('</div>');
    buf.writeln('<div class="persona-box">');
    buf.writeln(
      '<div class="persona-headline">${_escHtml(report.personaHeadline)}</div>',
    );
    buf.writeln(
      '<p class="persona-narrative">${_escHtml(report.personaNarrative)}</p>',
    );
    buf.writeln('</div>');

    // Quick 3-dimension summary bars
    buf.writeln('<div class="dim-grid">');
    for (final dim in report.dimensions) {
      final color = _scoreColor(dim.score);
      buf.writeln('<div class="dim-mini">');
      buf.writeln('<div class="dim-mini-head">');
      buf.writeln('<span class="dim-mini-title">${_escHtml(dim.title)}</span>');
      buf.writeln(
        '<span class="dim-mini-score" style="color: $color;">${dim.score} / 100</span>',
      );
      buf.writeln('</div>');
      buf.writeln('<div class="bar-track">');
      buf.writeln(
        '<div class="bar-fill" style="width: ${dim.score}%; background: $color;"></div>',
      );
      buf.writeln('</div>');
      buf.writeln(
        '<div class="dim-mini-level">${_escHtml(dim.levelLabel)}</div>',
      );
      buf.writeln('</div>');
    }
    buf.writeln('</div>');
    buf.writeln('</header>');

    // Fingerprint card
    final fp = report.fingerprint;
    buf.writeln('<section class="card">');
    buf.writeln('<h2>零權限裝置指紋與資訊熵</h2>');
    buf.writeln('<div class="fp-summary">');
    buf.writeln('<div class="kv-pill">');
    buf.writeln('<span class="kv-k">SHA-256 指紋雜湊</span>');
    buf.writeln('<code class="kv-v hash">${_escHtml(fp.sha256Hash)}</code>');
    buf.writeln('</div>');
    buf.writeln('<div class="kv-row">');
    buf.writeln('<div class="kv-pill">');
    buf.writeln('<span class="kv-k">估算資訊熵</span>');
    buf.writeln(
      '<span class="kv-v accent">${fp.estimatedEntropyBits.toStringAsFixed(1)} bits</span>',
    );
    buf.writeln('</div>');
    buf.writeln('<div class="kv-pill">');
    buf.writeln('<span class="kv-k">獨特性分級</span>');
    buf.writeln('<span class="kv-v">${_escHtml(fp.uniquenessTier)}</span>');
    buf.writeln('</div>');
    buf.writeln('</div>');
    if (device != null) {
      final p = device.passive;
      final batteryStr =
          '${p.batteryLevel >= 0 ? '${p.batteryLevel}%' : '未知'}${p.isCharging ? '（充電中）' : '（未充電）'}';
      buf.writeln(
        '<p class="muted">即時情境：電量 ${_escHtml(batteryStr)} · 網路 ${_escHtml(p.networkType)} · 移動 ${_escHtml(p.motionState.labelZh)}</p>',
      );
    }
    buf.writeln('</div>');
    buf.writeln('<div class="table-wrap"><table>');
    buf.writeln('<thead><tr><th>特徵欄位</th><th>觀測數值</th></tr></thead>');
    buf.writeln('<tbody>');
    fp.contributingSignals.forEach((key, value) {
      buf.writeln(
        '<tr><td><code>${_escHtml(key)}</code></td><td>${_escHtml(value)}</td></tr>',
      );
    });
    buf.writeln('</tbody></table></div>');
    buf.writeln('</section>');

    // 3 Dimensions detailed cards
    for (final dim in report.dimensions) {
      final color = _scoreColor(dim.score);
      buf.writeln('<section class="card">');
      buf.writeln('<div class="section-head">');
      buf.writeln('<h2>${_escHtml(dim.title)}</h2>');
      buf.writeln(
        '<span class="pill" style="border-color: $color; color: $color;">${dim.score} 分 · ${_escHtml(dim.levelLabel)}</span>',
      );
      buf.writeln('</div>');
      buf.writeln('<div class="bar-track bar-lg">');
      buf.writeln(
        '<div class="bar-fill" style="width: ${dim.score}%; background: $color;"></div>',
      );
      buf.writeln('</div>');
      buf.writeln('<p class="muted">${_escHtml(dim.summary)}</p>');

      if (dim.evidences.isNotEmpty) {
        buf.writeln('<div class="table-wrap"><table>');
        buf.writeln(
          '<thead><tr><th>來源</th><th>觀測訊號</th><th>實際數值</th><th>影響</th><th>演算法定價解讀</th></tr></thead>',
        );
        buf.writeln('<tbody>');
        for (final ev in dim.evidences) {
          final sign = ev.impactPoints > 0
              ? '+${ev.impactPoints}'
              : '${ev.impactPoints}';
          final impactClass = ev.impactPoints > 0
              ? 'impact-pos'
              : (ev.impactPoints < 0 ? 'impact-neg' : 'impact-neu');
          buf.writeln('<tr>');
          buf.writeln(
            '<td><span class="mod-tag">模組 ${_escHtml(ev.sourceModule)}</span></td>',
          );
          buf.writeln('<td><strong>${_escHtml(ev.signalName)}</strong></td>');
          buf.writeln('<td>${_escHtml(ev.observedValue)}</td>');
          buf.writeln('<td class="$impactClass">$sign</td>');
          buf.writeln('<td>${_escHtml(ev.pricingInterpretation)}</td>');
          buf.writeln('</tr>');
        }
        buf.writeln('</tbody></table></div>');
      }
      buf.writeln('</section>');
    }

    // Module B card
    buf.writeln('<section class="card">');
    buf.writeln('<h2>網路追蹤實體稽核（模組 B）</h2>');
    if (trackerAudit == null || trackerAudit.totalEvents == 0) {
      buf.writeln(
        '<p class="muted">尚未匯入或擷取網路追蹤資料（Android DNS 監測或 iOS App 隱私權報告）。</p>',
      );
    } else {
      final ratioPct = (trackerAudit.trackerRatio * 100).toStringAsFixed(1);
      buf.writeln('<div class="stats-grid">');
      buf.writeln(
        '<div class="stat-box"><div class="stat-val">${_escHtml(trackerAudit.sourceLabel)}</div><div class="stat-lbl">資料來源</div></div>',
      );
      buf.writeln(
        '<div class="stat-box"><div class="stat-val">${trackerAudit.totalEvents}</div><div class="stat-lbl">總連線事件</div></div>',
      );
      buf.writeln(
        '<div class="stat-box"><div class="stat-val">${trackerAudit.trackerEvents}（$ratioPct%）</div><div class="stat-lbl">追蹤連線數</div></div>',
      );
      buf.writeln(
        '<div class="stat-box"><div class="stat-val">${trackerAudit.uniqueTrackerDomains}</div><div class="stat-lbl">獨立追蹤網域</div></div>',
      );
      buf.writeln('</div>');

      if (trackerAudit.topEntities.isNotEmpty) {
        buf.writeln('<div class="table-wrap"><table>');
        buf.writeln(
          '<thead><tr><th>追蹤實體</th><th>命中次數</th><th>網域數</th><th>指紋等級</th><th>類別</th><th>定價關聯</th></tr></thead>',
        );
        buf.writeln('<tbody>');
        for (final entity in trackerAudit.topEntities) {
          buf.writeln('<tr>');
          buf.writeln('<td><strong>${_escHtml(entity.entity)}</strong></td>');
          buf.writeln('<td>${entity.totalHits}</td>');
          buf.writeln('<td>${entity.uniqueDomains}</td>');
          buf.writeln('<td>${entity.maxFingerprintingScore} / 3</td>');
          buf.writeln('<td>${_escHtml(entity.categories.join(', '))}</td>');
          buf.writeln('<td>${_escHtml(entity.pricingRelevance)}</td>');
          buf.writeln('</tr>');
        }
        buf.writeln('</tbody></table></div>');
      }
    }
    buf.writeln('</section>');

    // Module C card
    buf.writeln('<section class="card">');
    buf.writeln('<h2>雲端資料匯出亮點（模組 C）</h2>');
    if (cloudProfile == null || !cloudProfile.hasAnyData) {
      buf.writeln(
        '<p class="muted">尚未匯入 Meta（FB／IG）或 Google Takeout 本機資料封存檔。</p>',
      );
    } else {
      final meta = cloudProfile.metaSummary;
      if (meta != null && !meta.isEmpty) {
        buf.writeln('<h3>Meta（Facebook / Instagram）商業畫像</h3>');
        buf.writeln('<div class="stats-grid">');
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${meta.adInterests.length}</div><div class="stat-lbl">推論廣告興趣</div></div>',
        );
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${meta.offMetaCompanies.length}</div><div class="stat-lbl">Off-Meta 回傳企業</div></div>',
        );
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${meta.totalOffMetaEvents}</div><div class="stat-lbl">外部回傳事件數</div></div>',
        );
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${meta.customAudienceAdvertisers.length}</div><div class="stat-lbl">自訂受眾廣告主</div></div>',
        );
        buf.writeln('</div>');

        if (meta.adInterests.isNotEmpty) {
          buf.writeln('<div class="tag-cloud">');
          for (final tag in meta.adInterests.take(18)) {
            buf.writeln('<span class="chip">${_escHtml(tag)}</span>');
          }
          buf.writeln('</div>');
        }

        if (meta.offMetaCompanies.isNotEmpty) {
          buf.writeln('<div class="table-wrap"><table>');
          buf.writeln(
            '<thead><tr><th>外部回傳企業</th><th>事件次數</th><th>回傳行為類型</th></tr></thead>',
          );
          buf.writeln('<tbody>');
          for (final company in meta.offMetaCompanies) {
            buf.writeln('<tr>');
            buf.writeln(
              '<td><strong>${_escHtml(company.companyName)}</strong></td>',
            );
            buf.writeln('<td>${company.eventCount}</td>');
            buf.writeln('<td>${_escHtml(company.eventTypes.join(', '))}</td>');
            buf.writeln('</tr>');
          }
          buf.writeln('</tbody></table></div>');
        }
      }

      final google = cloudProfile.googleSummary;
      if (google != null && !google.isEmpty) {
        buf.writeln('<h3>Google Takeout 搜尋與定位摘要</h3>');
        buf.writeln('<div class="stats-grid">');
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${google.totalActivityRecords}</div><div class="stat-lbl">活動紀錄筆數</div></div>',
        );
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${google.locationPointCount}</div><div class="stat-lbl">定位紀錄點數</div></div>',
        );
        buf.writeln(
          '<div class="stat-box"><div class="stat-val">${google.estimatedUniquePlaces}</div><div class="stat-lbl">推估常去地點</div></div>',
        );
        buf.writeln('</div>');

        if (google.shoppingAndTravelSignals.isNotEmpty) {
          buf.writeln('<div class="tag-cloud">');
          for (final sig in google.shoppingAndTravelSignals) {
            buf.writeln('<span class="chip chip-amber">${_escHtml(sig)}</span>');
          }
          buf.writeln('</div>');
        }
      }
    }
    buf.writeln('</section>');

    // Actionable tips
    buf.writeln('<section class="card">');
    buf.writeln('<h2>個人化防護與抗動態定價建議</h2>');
    buf.writeln('<ol class="tips-list">');
    for (final tip in report.actionableTips) {
      buf.writeln('<li>${_escHtml(tip)}</li>');
    }
    buf.writeln('</ol>');
    buf.writeln('</section>');

    buf.writeln('<footer class="footer">');
    buf.writeln(
      '本報告由 Know My Price 於裝置端離線運算產生，無任何外部字型、腳本或雲端連線，確保您的個人隱私完全留在本地。',
    );
    buf.writeln('</footer>');
    buf.writeln('</div>');
    buf.writeln('</body>');
    buf.writeln('</html>');

    return buf.toString();
  }

  String _scoreColor(int score) {
    if (score >= 70) return '#f43f5e';
    if (score >= 45) return '#f59e0b';
    return '#10b981';
  }

  String _formatTimestamp(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  String _escMd(String input) {
    return input
        .replaceAll('\r\n', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('|', r'\|');
  }

  String _escHtml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static const String _inlineCss = '''
:root {
  color-scheme: dark;
  --bg: #0b1120;
  --surface: #131c31;
  --surface-alt: #1b2742;
  --border: #2a3a5c;
  --text: #f1f5f9;
  --muted: #94a3b8;
  --accent: #38bdf8;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  padding: 24px 16px 48px;
  background: radial-gradient(circle at top right, #1e293b 0%, var(--bg) 55%);
  color: var(--text);
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang TC", "Noto Sans TC", "Microsoft JhengHei", sans-serif;
  line-height: 1.65;
}
.container { max-width: 980px; margin: 0 auto; display: flex; flex-direction: column; gap: 20px; }
.card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 16px;
  padding: 24px;
  box-shadow: 0 12px 32px rgba(2, 6, 23, 0.45);
}
.hero-top { display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap; }
.eyebrow { font-size: 12px; letter-spacing: 0.12em; color: var(--accent); font-weight: 700; margin-bottom: 6px; }
h1 { margin: 0 0 6px; font-size: 26px; line-height: 1.25; }
h2 { margin: 0 0 14px; font-size: 19px; color: #f8fafc; }
h3 { margin: 18px 0 10px; font-size: 15px; color: #cbd5e1; }
.meta { margin: 0; font-size: 13px; color: var(--muted); }
.muted { color: var(--muted); font-size: 14px; margin: 8px 0 14px; }
.badge-demo {
  display: inline-block; margin-top: 8px; padding: 3px 10px; border-radius: 999px;
  background: rgba(245, 158, 11, 0.16); border: 1px solid #f59e0b; color: #fbbf24; font-size: 12px; font-weight: 600;
}
.score-ring {
  width: 112px; height: 112px; border-radius: 50%;
  border: 5px solid var(--accent);
  background: var(--surface-alt);
  display: flex; flex-direction: column; align-items: center; justify-content: center;
  flex-shrink: 0;
}
.score-num { font-size: 34px; font-weight: 800; line-height: 1; color: var(--accent); }
.score-label { font-size: 11px; color: var(--muted); margin-top: 4px; }
.persona-box {
  margin-top: 18px; padding: 16px; border-radius: 12px;
  background: var(--surface-alt); border-left: 4px solid var(--accent);
}
.persona-headline { font-size: 18px; font-weight: 700; color: #ffffff; margin-bottom: 6px; }
.persona-narrative { margin: 0; font-size: 14px; color: #cbd5e1; }
.dim-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 14px; margin-top: 18px; }
.dim-mini { background: var(--surface-alt); border: 1px solid var(--border); border-radius: 12px; padding: 14px; }
.dim-mini-head { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; margin-bottom: 8px; }
.dim-mini-title { font-size: 13px; font-weight: 600; color: #e2e8f0; }
.dim-mini-score { font-size: 14px; font-weight: 700; }
.dim-mini-level { margin-top: 6px; font-size: 12px; color: var(--muted); }
.bar-track { width: 100%; height: 8px; background: #0f172a; border-radius: 999px; overflow: hidden; }
.bar-lg { height: 10px; margin-bottom: 10px; }
.bar-fill { height: 100%; border-radius: 999px; }
.section-head { display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; margin-bottom: 10px; }
.section-head h2 { margin: 0; }
.pill { font-size: 13px; font-weight: 700; padding: 4px 12px; border-radius: 999px; border: 1px solid; background: rgba(15, 23, 42, 0.6); }
.fp-summary { display: flex; flex-direction: column; gap: 10px; margin-bottom: 14px; }
.kv-row { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 10px; }
.kv-pill { background: var(--surface-alt); border: 1px solid var(--border); border-radius: 10px; padding: 10px 14px; display: flex; flex-direction: column; gap: 4px; }
.kv-k { font-size: 12px; color: var(--muted); }
.kv-v { font-size: 14px; font-weight: 600; color: #f8fafc; }
.kv-v.accent { color: var(--accent); font-size: 18px; }
.hash { word-break: break-all; font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12px; color: #7dd3fc; }
.stats-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: 12px; margin-bottom: 16px; }
.stat-box { background: var(--surface-alt); border: 1px solid var(--border); border-radius: 12px; padding: 12px 14px; }
.stat-val { font-size: 18px; font-weight: 700; color: #f8fafc; }
.stat-lbl { font-size: 12px; color: var(--muted); margin-top: 2px; }
.table-wrap { width: 100%; overflow-x: auto; margin-top: 8px; }
table { width: 100%; border-collapse: collapse; font-size: 13px; }
th, td { text-align: left; padding: 10px 12px; border-bottom: 1px solid var(--border); vertical-align: top; }
th { color: var(--muted); font-weight: 600; background: rgba(15, 23, 42, 0.55); white-space: nowrap; }
code { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12px; color: #93c5fd; }
.mod-tag { display: inline-block; padding: 2px 8px; border-radius: 6px; background: #1e3a5f; color: #bae6fd; font-size: 12px; font-weight: 600; white-space: nowrap; }
.impact-pos { color: #fb7185; font-weight: 700; white-space: nowrap; }
.impact-neg { color: #34d399; font-weight: 700; white-space: nowrap; }
.impact-neu { color: var(--muted); font-weight: 600; white-space: nowrap; }
.tag-cloud { display: flex; flex-wrap: wrap; gap: 8px; margin: 12px 0 16px; }
.chip { padding: 4px 10px; border-radius: 999px; background: #1e293b; border: 1px solid #334155; font-size: 12px; color: #e2e8f0; }
.chip-amber { border-color: rgba(245, 158, 11, 0.5); background: rgba(245, 158, 11, 0.12); color: #fde68a; }
.tips-list { margin: 0; padding-left: 20px; display: flex; flex-direction: column; gap: 10px; font-size: 14px; color: #e2e8f0; }
.footer { text-align: center; font-size: 12px; color: var(--muted); padding-top: 6px; }
@media (max-width: 600px) {
  .card { padding: 18px; }
  h1 { font-size: 21px; }
}
''';
}
