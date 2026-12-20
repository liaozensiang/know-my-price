import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/contracts/service_contracts.dart';
import '../core/models/models.dart';
import '../core/platform/native_bridge.dart';

/// Central ChangeNotifier orchestrating live & demo state across Modules A–D.
///
/// Strictly depends on abstract contracts in `lib/core/contracts/`,
/// `lib/core/platform/native_bridge.dart`, and `lib/core/models/`.
class AppController extends ChangeNotifier {
  AppController({
    required NativeBridge nativeBridge,
    required this._trackerMatcher,
    required this._localDb,
    required this._iosReportParser,
    required this._cloudExportParser,
    required this._fingerprintService,
    required this._pricingScoringEngine,
    required this._reportExporter,
    NativeBridge? demoBridge,
    this._demoTrackerBuilder,
    this._demoCloudBuilder,
    bool initialDemoMode = false,
  }) : _liveBridge = nativeBridge,
       _demoBridge = demoBridge ?? MockNativeBridge(),
       _ownsDemoBridge = demoBridge == null,
       _isDemoMode = initialDemoMode;

  final NativeBridge _liveBridge;
  final NativeBridge _demoBridge;
  final bool _ownsDemoBridge;
  final TrackerMatcherService _trackerMatcher;
  final LocalDatabaseService _localDb;
  final IosPrivacyReportParser _iosReportParser;
  final CloudExportParser _cloudExportParser;
  final DeviceFingerprintService _fingerprintService;
  final PricingScoringEngine _pricingScoringEngine;
  final ReportExporter _reportExporter;
  final TrackerAuditResult Function()? _demoTrackerBuilder;
  final CloudProfileResult Function()? _demoCloudBuilder;

  bool _isDemoMode;
  bool _isLoading = false;
  bool _isRefreshingSignals = false;
  bool _isFetchingIpGeo = false;
  bool _isImportingFile = false;
  bool _isExportingReport = false;
  bool _isDisposed = false;

  String? _statusMessage;
  String? _errorMessage;

  // Live state
  DeviceSnapshot? _liveDeviceSnapshot;
  DnsVpnStatus _liveVpnStatus = const DnsVpnStatus(
    supported: false,
    isRunning: false,
    totalQueriesCaptured: 0,
    privateDnsMode: 'unknown',
  );
  List<DnsQueryEvent> _liveDnsEvents = const [];
  TrackerAuditResult? _liveTrackerAudit;
  CloudProfileResult _liveCloudProfile = const CloudProfileResult();

  // Demo state
  DeviceSnapshot? _demoDeviceSnapshot;
  DnsVpnStatus _demoVpnStatus = const DnsVpnStatus(
    supported: true,
    isRunning: true,
    totalQueriesCaptured: 42,
    privateDnsMode: 'off',
  );
  TrackerAuditResult? _demoTrackerAudit;
  CloudProfileResult _demoCloudProfile = const CloudProfileResult();

  DynamicPricingReport? _pricingReport;
  StreamSubscription<DnsQueryEvent>? _dnsSubscription;

  // Public getters
  bool get isDemoMode => _isDemoMode;
  bool get isLoading => _isLoading;
  bool get isRefreshingSignals => _isRefreshingSignals;
  bool get isFetchingIpGeo => _isFetchingIpGeo;
  bool get isImportingFile => _isImportingFile;
  bool get isExportingReport => _isExportingReport;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  int get trackerDomainCount => _trackerMatcher.domainCount;

  NativeBridge get _activeBridge => _isDemoMode ? _demoBridge : _liveBridge;

  DeviceSnapshot? get deviceSnapshot =>
      _isDemoMode ? _demoDeviceSnapshot : _liveDeviceSnapshot;

  DnsVpnStatus get vpnStatus => _isDemoMode ? _demoVpnStatus : _liveVpnStatus;

  TrackerAuditResult? get trackerAudit =>
      _isDemoMode ? _demoTrackerAudit : _liveTrackerAudit;

  CloudProfileResult get cloudProfile =>
      _isDemoMode ? _demoCloudProfile : _liveCloudProfile;

  DynamicPricingReport? get pricingReport => _pricingReport;

  DeviceFingerprintResult? get deviceFingerprint {
    if (_pricingReport != null) return _pricingReport!.fingerprint;
    final snap = deviceSnapshot;
    if (snap == null) return null;
    return _fingerprintService.compute(snap.passive);
  }

  void clearMessages() {
    if (_statusMessage == null && _errorMessage == null) return;
    _statusMessage = null;
    _errorMessage = null;
  }

  void _setStatus(String message) {
    _statusMessage = message;
    _errorMessage = null;
  }

  void _setError(String message) {
    _errorMessage = message;
    _statusMessage = null;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  Future<void> initialize() async {
    _isLoading = true;
    _notify();

    try {
      await _trackerMatcher.ensureLoaded();
      await _localDb.init();

      final pendingSharedPath = await _liveBridge.getPendingSharedFile();

      // Scan passive + existing active signals (without prompting permissions on startup)
      final passive = await _liveBridge.getPassiveDeviceSignals();
      final active = await _liveBridge.getActiveDeviceSignals(
        requestPermissions: false,
      );
      _liveDeviceSnapshot = DeviceSnapshot(passive: passive, active: active);

      // Check VPN status + drain pending DNS events + load saved history from SQLite
      _liveVpnStatus = await _liveBridge.getDnsVpnStatus();
      final pendingDns = await _liveBridge.drainPendingDnsEvents();
      if (pendingDns.isNotEmpty) {
        final enrichedPending = pendingDns.map(_enrichDnsEvent).toList();
        await _localDb.insertDnsEvents(enrichedPending);
      }

      final savedDns = await _localDb.getRecentDnsEvents(limit: 500);
      _liveDnsEvents = savedDns.map(_enrichDnsEvent).toList();
      if (_liveDnsEvents.isNotEmpty) {
        _liveTrackerAudit = _trackerMatcher.summarizeDnsEvents(_liveDnsEvents);
      }

      // Subscribe to live DNS event stream
      await _dnsSubscription?.cancel();
      _dnsSubscription = _liveBridge.dnsEventStream().listen(
        _onLiveDnsEvent,
        onError: (_) {},
      );

      if (_isDemoMode) {
        await _prepareDemoData();
      }

      if (pendingSharedPath != null && pendingSharedPath.isNotEmpty) {
        await importFilePath(pendingSharedPath);
      } else {
        _recomputeReport();
      }
    } catch (e) {
      _setError('初始化時發生錯誤：$e');
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  DnsQueryEvent _enrichDnsEvent(DnsQueryEvent event) {
    if (event.trackerInfo != null) return event;
    final matched = _trackerMatcher.matchDomain(event.domain);
    return matched != null ? event.copyWith(trackerInfo: matched) : event;
  }

  Future<void> _onLiveDnsEvent(DnsQueryEvent rawEvent) async {
    if (_isDisposed) return;
    final enriched = _enrichDnsEvent(rawEvent);
    try {
      await _localDb.insertDnsEvent(enriched);
    } catch (_) {
      // Ignore transient DB write failures during stream ingestion.
    }

    _liveDnsEvents = [enriched, ..._liveDnsEvents];
    if (_liveDnsEvents.length > 500) {
      _liveDnsEvents = _liveDnsEvents.sublist(0, 500);
    }
    _liveTrackerAudit = _trackerMatcher.summarizeDnsEvents(_liveDnsEvents);
    _liveVpnStatus = DnsVpnStatus(
      supported: _liveVpnStatus.supported,
      isRunning: _liveVpnStatus.isRunning,
      totalQueriesCaptured: _liveVpnStatus.totalQueriesCaptured + 1,
      privateDnsMode: _liveVpnStatus.privateDnsMode,
    );

    if (!_isDemoMode) {
      _recomputeReport();
      _notify();
    }
  }

  Future<void> toggleDemoMode(bool enabled) async {
    if (_isDemoMode == enabled && _pricingReport != null) return;
    _isDemoMode = enabled;
    if (enabled) {
      await _prepareDemoData();
      _setStatus('已開啟示範模式（載入 3 層模擬數位足跡）');
    } else {
      if (_liveDeviceSnapshot == null) {
        await refreshDeviceSignals(requestActivePermissions: false);
      }
      _setStatus('已切換回真實本機裝置模式');
    }
    _recomputeReport();
    _notify();
  }

  Future<void> _prepareDemoData() async {
    final passive = await _demoBridge.getPassiveDeviceSignals();
    final active = await _demoBridge.getActiveDeviceSignals(
      requestPermissions: false,
    );
    _demoDeviceSnapshot = DeviceSnapshot(
      passive: passive,
      active: active,
      ipGeo: _demoDeviceSnapshot?.ipGeo,
    );
    _demoVpnStatus = await _demoBridge.getDnsVpnStatus();
    if (!_demoVpnStatus.isRunning && _demoVpnStatus.supported) {
      _demoVpnStatus = const DnsVpnStatus(
        supported: true,
        isRunning: true,
        totalQueriesCaptured: 42,
        privateDnsMode: 'off',
      );
    }
    _demoTrackerAudit =
        _demoTrackerBuilder?.call() ?? _buildFallbackDemoTrackerAudit();
    _demoCloudProfile =
        _demoCloudBuilder?.call() ?? _buildFallbackDemoCloudProfile();
  }

  Future<void> refreshDeviceSignals({
    bool requestActivePermissions = false,
  }) async {
    _isRefreshingSignals = true;
    _notify();
    try {
      final passive = await _activeBridge.getPassiveDeviceSignals();
      final active = await _activeBridge.getActiveDeviceSignals(
        requestPermissions: requestActivePermissions,
      );
      final existingIpGeo = deviceSnapshot?.ipGeo;
      final snapshot = DeviceSnapshot(
        passive: passive,
        active: active,
        ipGeo: existingIpGeo,
      );
      if (_isDemoMode) {
        _demoDeviceSnapshot = snapshot;
      } else {
        _liveDeviceSnapshot = snapshot;
        _liveVpnStatus = await _liveBridge.getDnsVpnStatus();
      }
      _recomputeReport();
      _setStatus(
        requestActivePermissions ? '已更新進階授權與裝置訊號' : '已重新掃描本機裝置訊號',
      );
    } catch (e) {
      _setError('掃描裝置訊號失敗：$e');
    } finally {
      _isRefreshingSignals = false;
      _notify();
    }
  }

  Future<void> fetchOptionalIpGeo() async {
    _isFetchingIpGeo = true;
    _notify();
    try {
      final geo = await _activeBridge.fetchOptionalIpGeo();
      if (geo == null) {
        _setError('無法取得 IP 地區資訊（請確認網路連線）');
      } else {
        final current = deviceSnapshot;
        if (current != null) {
          final updated = DeviceSnapshot(
            passive: current.passive,
            active: current.active,
            ipGeo: geo,
          );
          if (_isDemoMode) {
            _demoDeviceSnapshot = updated;
          } else {
            _liveDeviceSnapshot = updated;
          }
          _recomputeReport();
        }
        final locationText = [
          geo.city,
          geo.country,
        ].where((s) => s != null && s.isNotEmpty).join(', ');
        _setStatus(
          '已透過 IP 推估位置：${locationText.isEmpty ? geo.ip : locationText}',
        );
      }
    } catch (e) {
      _setError('IP 地區查詢失敗：$e');
    } finally {
      _isFetchingIpGeo = false;
      _notify();
    }
  }

  Future<void> openUsageStatsSettings() async {
    final ok = await _activeBridge.openUsageStatsSettings();
    if (ok) {
      _setStatus('已開啟系統「使用情況存取權」設定，授權後請返回重新掃描');
    } else {
      _setError('目前平台不支援使用情況存取設定（僅限 Android）');
    }
    _notify();
  }

  Future<void> openPrivateDnsSettings() async {
    final ok = await _activeBridge.openPrivateDnsSettings();
    if (ok) {
      _setStatus('已開啟網路設定，請暫時將「私人 DNS」設為關閉以攔截明文 DNS');
    } else {
      _setError('無法直接開啟網路設定，請手動前往系統「網路與網際網路 → 私人 DNS」');
    }
    _notify();
  }

  Future<void> startDnsVpn({String upstreamDns = '1.1.1.1'}) async {
    try {
      final result = await _activeBridge.startDnsVpn(upstreamDns: upstreamDns);
      final status = await _activeBridge.getDnsVpnStatus();
      if (_isDemoMode) {
        _demoVpnStatus = status;
      } else {
        _liveVpnStatus = status;
      }
      if (result.started) {
        if (result.privateDnsMode == 'strict' ||
            result.privateDnsMode == 'opportunistic' ||
            result.privateDnsMode == 'hostname') {
          _setStatus('本機 DNS VPN 已啟動，但偵測到私人 DNS 開啟中，可能影響攔截完整度');
        } else {
          _setStatus('本機 DNS-only VPN 監控已啟動（100% 本機封包解析）');
        }
      } else {
        _setError(_formatVpnFailure(result.reason));
      }
    } catch (e) {
      _setError('啟動 DNS VPN 失敗：$e');
    }
    _notify();
  }

  String _formatVpnFailure(String reason) {
    switch (reason) {
      case 'denied':
        return '您已取消 VPN 授權，無法啟動本機 DNS 監控';
      case 'unsupported_on_ios':
        return 'iOS 平台請使用下方「匯入 App 隱私權報告 (.ndjson)」功能';
      case 'unsupported_platform':
        return '目前平台不支援 Android 本機 DNS VPN 監控';
      default:
        return '無法啟動本機 DNS VPN（原因：$reason）';
    }
  }

  Future<void> stopDnsVpn() async {
    try {
      await _activeBridge.stopDnsVpn();
      if (!_isDemoMode) {
        final pending = await _liveBridge.drainPendingDnsEvents();
        if (pending.isNotEmpty) {
          final enriched = pending.map(_enrichDnsEvent).toList();
          await _localDb.insertDnsEvents(enriched);
          final saved = await _localDb.getRecentDnsEvents(limit: 500);
          _liveDnsEvents = saved.map(_enrichDnsEvent).toList();
          _liveTrackerAudit = _trackerMatcher.summarizeDnsEvents(
            _liveDnsEvents,
          );
          _recomputeReport();
        }
        _liveVpnStatus = await _liveBridge.getDnsVpnStatus();
      } else {
        _demoVpnStatus = await _demoBridge.getDnsVpnStatus();
      }
      _setStatus('已停止本機 DNS 監控');
    } catch (e) {
      _setError('停止 DNS VPN 失敗：$e');
    }
    _notify();
  }

  Future<void> clearDnsHistory() async {
    try {
      if (_isDemoMode) {
        _demoTrackerAudit = TrackerAuditResult.empty('模擬監控（已清空）');
      } else {
        await _localDb.clearDnsEvents();
        _liveDnsEvents = const [];
        _liveTrackerAudit = null;
      }
      _recomputeReport();
      _setStatus('已清空所有追蹤與 DNS 紀錄');
    } catch (e) {
      _setError('清空紀錄失敗：$e');
    }
    _notify();
  }

  Future<void> importFileFromPicker() async {
    _isImportingFile = true;
    _notify();
    try {
      PlatformFile? picked;
      try {
        picked = await FilePicker.pickFile(
          dialogTitle: '選擇隱私報告 (.ndjson) 或巨頭匯出檔 (.json / .zip)',
          type: FileType.custom,
          allowedExtensions: const ['ndjson', 'json', 'zip'],
        );
      } on PlatformException {
        // Fallback for devices whose system file picker rejects custom .ndjson MIME filters.
        picked = await FilePicker.pickFile(
          dialogTitle: '選擇隱私報告或巨頭匯出檔',
          type: FileType.any,
        );
      }

      if (picked == null) {
        _isImportingFile = false;
        _notify();
        return;
      }

      String? filePath = picked.path;
      if (filePath == null || filePath.isEmpty) {
        final bytes = await picked.readAsBytes();
        final tempDir = await getTemporaryDirectory();
        final safeName = picked.name.isEmpty ? 'imported_file' : picked.name;
        final tempFile = File(
          p.join(
            tempDir.path,
            'kmp_import_${DateTime.now().millisecondsSinceEpoch}_$safeName',
          ),
        );
        await tempFile.writeAsBytes(bytes, flush: true);
        filePath = tempFile.path;
      }

      await importFilePath(filePath);
    } catch (e) {
      _setError('選擇檔案失敗：$e');
      _isImportingFile = false;
      _notify();
    }
  }

  Future<void> importFilePath(String path) async {
    _isImportingFile = true;
    _notify();
    try {
      await _trackerMatcher.ensureLoaded();
      final lower = path.toLowerCase();

      AutoParsedCloudFile parsed = await _cloudExportParser.parseFileFromPath(
        path,
        _trackerMatcher,
      );

      // Direct fallback for iOS .ndjson files if cloud parser returns unknown
      if (parsed.detectedType == 'unknown' && lower.endsWith('.ndjson')) {
        final iosAudit = await _iosReportParser.parseNdjsonFile(
          path,
          _trackerMatcher,
        );
        parsed = AutoParsedCloudFile(
          iosTrackerAudit: iosAudit,
          detectedType: 'ios_ndjson',
          message:
              '已成功匯入 iOS App 隱私權報告（共 ${iosAudit.totalEvents} 筆連線、${iosAudit.trackerEvents} 筆追蹤器）',
        );
      }

      if (parsed.detectedType == 'unknown') {
        _setError(
          parsed.message.isNotEmpty
              ? parsed.message
              : '無法辨識此檔案格式，請匯入 iOS .ndjson、Meta JSON/ZIP 或 Google Takeout JSON/ZIP',
        );
      } else {
        // Switch to live mode if user imports their own real file
        if (_isDemoMode) {
          _isDemoMode = false;
          if (_liveDeviceSnapshot == null) {
            final passive = await _liveBridge.getPassiveDeviceSignals();
            final active = await _liveBridge.getActiveDeviceSignals(
              requestPermissions: false,
            );
            _liveDeviceSnapshot = DeviceSnapshot(
              passive: passive,
              active: active,
            );
          }
        }

        if (parsed.iosTrackerAudit != null) {
          _liveTrackerAudit = parsed.iosTrackerAudit;
        }
        if (parsed.metaSummary != null || parsed.googleSummary != null) {
          _liveCloudProfile = CloudProfileResult(
            metaSummary: parsed.metaSummary ?? _liveCloudProfile.metaSummary,
            googleSummary:
                parsed.googleSummary ?? _liveCloudProfile.googleSummary,
          );
        }
        _recomputeReport();
        _setStatus(parsed.message);
      }
    } catch (e) {
      _setError('解析匯入檔案時發生錯誤：$e');
    } finally {
      _isImportingFile = false;
      _notify();
    }
  }

  String? generateReportPreview({required bool asHtml}) {
    final report = _pricingReport;
    if (report == null) return null;
    if (asHtml) {
      return _reportExporter.toHtml(
        report,
        device: deviceSnapshot,
        trackerAudit: trackerAudit,
        cloudProfile: cloudProfile,
      );
    }
    return _reportExporter.toMarkdown(
      report,
      device: deviceSnapshot,
      trackerAudit: trackerAudit,
      cloudProfile: cloudProfile,
    );
  }

  Future<String?> exportAndShareReport({required bool asHtml}) async {
    final report = _pricingReport;
    if (report == null) {
      _setError('尚無可匯出的剖析報告，請先完成掃描');
      _notify();
      return null;
    }

    _isExportingReport = true;
    _notify();
    try {
      final content = asHtml
          ? _reportExporter.toHtml(
              report,
              device: deviceSnapshot,
              trackerAudit: trackerAudit,
              cloudProfile: cloudProfile,
            )
          : _reportExporter.toMarkdown(
              report,
              device: deviceSnapshot,
              trackerAudit: trackerAudit,
              cloudProfile: cloudProfile,
            );

      final tempDir = await getTemporaryDirectory();
      final ext = asHtml ? 'html' : 'md';
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filePath = p.join(tempDir.path, 'know_my_price_report_$ts.$ext');
      final file = File(filePath);
      await file.writeAsString(content, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          subject: 'Know My Price — 動態定價剖析報告',
          text: '由 Know My Price 100% 本機離線產出的數位足跡與動態定價風險報告。',
        ),
      );

      _setStatus('已產出並分享 ${asHtml ? "HTML" : "Markdown"} 報告');
      return filePath;
    } catch (e) {
      _setError('匯出報告失敗：$e');
      return null;
    } finally {
      _isExportingReport = false;
      _notify();
    }
  }

  void _recomputeReport() {
    final snapshot = deviceSnapshot;
    if (snapshot == null) return;
    _pricingReport = _pricingScoringEngine.evaluate(
      device: snapshot,
      trackerAudit: trackerAudit,
      cloudProfile: cloudProfile,
      isDemoData: _isDemoMode,
    );
  }

  TrackerAuditResult _buildFallbackDemoTrackerAudit() {
    final now = DateTime.now().millisecondsSinceEpoch;
    const metaInfo = TrackerEntityInfo(
      matchedDomain: 'graph.facebook.com',
      entity: 'Meta Platforms',
      categories: ['Advertising', 'Cross-Site Tracking', 'Social'],
      fingerprintingScore: 3,
      prevalence: 0.42,
      pricingRelevance: '跨 App 行為歸因與受眾再行銷，直接強化消費分群精準度。',
    );
    const googleInfo = TrackerEntityInfo(
      matchedDomain: 'app-measurement.com',
      entity: 'Google LLC',
      categories: ['Analytics', 'Advertising', 'Attribution'],
      fingerprintingScore: 2,
      prevalence: 0.78,
      pricingRelevance: '即時追蹤比價停留與結帳放棄事件，易觸發動態促銷或差價測試。',
    );
    const appsFlyerInfo = TrackerEntityInfo(
      matchedDomain: 'launches.appsflyer.com',
      entity: 'AppsFlyer',
      categories: ['Attribution', 'Fingerprinting'],
      fingerprintingScore: 3,
      prevalence: 0.24,
      pricingRelevance: '跨 App 安裝歸因與裝置指紋綁定，將廣告來源對應至消費意願。',
    );
    const criteoInfo = TrackerEntityInfo(
      matchedDomain: 'bidder.criteo.com',
      entity: 'Criteo',
      categories: ['Advertising', 'Retargeting', 'Data Broker'],
      fingerprintingScore: 3,
      prevalence: 0.19,
      pricingRelevance: '電商與旅宿動態再行銷競價，對高回訪商品呈現差異化出價。',
    );

    return TrackerAuditResult(
      sourceLabel: '示範資料（Android DNS + iOS 隱私報告整合）',
      totalEvents: 42,
      trackerEvents: 27,
      uniqueTrackerDomains: 11,
      topEntities: const [
        EntityHitSummary(
          entity: 'Meta Platforms',
          totalHits: 10,
          uniqueDomains: 3,
          categories: ['Advertising', 'Cross-Site Tracking'],
          maxFingerprintingScore: 3,
          pricingRelevance: '跨 App 行為歸因與受眾再行銷，直接強化消費分群精準度。',
          associatedApps: ['蝦皮購物', 'Agoda', 'Uber'],
        ),
        EntityHitSummary(
          entity: 'Google LLC',
          totalHits: 8,
          uniqueDomains: 4,
          categories: ['Analytics', 'Advertising', 'Attribution'],
          maxFingerprintingScore: 2,
          pricingRelevance: '即時追蹤比價停留與結帳放棄事件，易觸發動態促銷或差價測試。',
          associatedApps: ['Agoda', 'Uber Eats', '蝦皮購物'],
        ),
        EntityHitSummary(
          entity: 'AppsFlyer',
          totalHits: 5,
          uniqueDomains: 2,
          categories: ['Attribution', 'Fingerprinting'],
          maxFingerprintingScore: 3,
          pricingRelevance: '跨 App 安裝歸因與裝置指紋綁定，將廣告來源對應至消費意願。',
          associatedApps: ['Uber', 'Agoda'],
        ),
        EntityHitSummary(
          entity: 'Criteo',
          totalHits: 4,
          uniqueDomains: 2,
          categories: ['Advertising', 'Retargeting', 'Data Broker'],
          maxFingerprintingScore: 3,
          pricingRelevance: '電商與旅宿動態再行銷競價，對高回訪商品呈現差異化出價。',
          associatedApps: ['蝦皮購物', 'Agoda'],
        ),
      ],
      appBreakdowns: const [
        AppTrackerBreakdown(
          appIdentifier: 'Agoda (旅遊訂房)',
          totalNetworkHits: 16,
          trackerHits: 12,
          trackerEntities: ['Meta Platforms', 'Google LLC', 'Criteo', 'AppsFlyer'],
          sensorAccessCounts: {'location': 4, 'photos': 1},
        ),
        AppTrackerBreakdown(
          appIdentifier: '蝦皮購物 (電商)',
          totalNetworkHits: 15,
          trackerHits: 9,
          trackerEntities: ['Meta Platforms', 'Google LLC', 'Criteo'],
          sensorAccessCounts: {'location': 2, 'camera': 1},
        ),
        AppTrackerBreakdown(
          appIdentifier: 'Uber (叫車交通)',
          totalNetworkHits: 11,
          trackerHits: 6,
          trackerEntities: ['AppsFlyer', 'Google LLC', 'Meta Platforms'],
          sensorAccessCounts: {'location': 9},
        ),
      ],
      recentDnsEvents: [
        DnsQueryEvent(
          domain: 'graph.facebook.com',
          queryType: 'A',
          timestampMs: now - 45000,
          foregroundAppHint: 'Agoda',
          trackerInfo: metaInfo,
        ),
        DnsQueryEvent(
          domain: 'bidder.criteo.com',
          queryType: 'HTTPS',
          timestampMs: now - 90000,
          foregroundAppHint: '蝦皮購物',
          trackerInfo: criteoInfo,
        ),
        DnsQueryEvent(
          domain: 'launches.appsflyer.com',
          queryType: 'A',
          timestampMs: now - 150000,
          foregroundAppHint: 'Uber',
          trackerInfo: appsFlyerInfo,
        ),
        DnsQueryEvent(
          domain: 'app-measurement.com',
          queryType: 'AAAA',
          timestampMs: now - 210000,
          foregroundAppHint: 'Agoda',
          trackerInfo: googleInfo,
        ),
        DnsQueryEvent(
          domain: 'api.agoda.com',
          queryType: 'A',
          timestampMs: now - 260000,
          foregroundAppHint: 'Agoda',
        ),
      ],
      generatedAtMs: now,
    );
  }

  CloudProfileResult _buildFallbackDemoCloudProfile() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return CloudProfileResult(
      metaSummary: MetaExportSummary(
        adInterests: const [
          '商務艙機票',
          '五星級飯店',
          '精品手錶',
          'Apple 旗艦裝置',
          '海外自助旅遊',
          '高回饋信用卡',
          '精品咖啡',
          '智慧居家',
          '機場接送',
          '米其林餐廳',
        ],
        offMetaCompanies: [
          OffMetaCompanyEvent(
            companyName: 'Agoda',
            eventCount: 38,
            eventTypes: const ['VIEW_CONTENT', 'SEARCH', 'INITIATE_CHECKOUT'],
            lastEventTimestampMs: now - 3600000,
          ),
          OffMetaCompanyEvent(
            companyName: '蝦皮購物 Shopee TW',
            eventCount: 29,
            eventTypes: const ['ADD_TO_CART', 'PURCHASE', 'VIEW_CONTENT'],
            lastEventTimestampMs: now - 7200000,
          ),
          OffMetaCompanyEvent(
            companyName: 'Uber Eats',
            eventCount: 21,
            eventTypes: const ['PURCHASE', 'ACTIVATE_APP'],
            lastEventTimestampMs: now - 14400000,
          ),
          OffMetaCompanyEvent(
            companyName: 'Booking.com',
            eventCount: 14,
            eventTypes: const ['SEARCH', 'VIEW_CONTENT'],
            lastEventTimestampMs: now - 86400000,
          ),
        ],
        customAudienceAdvertisers: const [
          '國泰世華銀行 CUBE',
          '長榮航空 EVA Air',
          '星宇航空 STARLUX',
          'Agoda International',
          'PChome 24h 購物',
          '誠品生活 eslite',
          '新光三越百貨',
        ],
        totalOffMetaEvents: 102,
        parsedFiles: const [
          'ads_interests.json',
          'your_off_facebook_activity.json',
          'advertisers_using_your_activity_or_information.json',
        ],
        parsedAtMs: now,
      ),
      googleSummary: GoogleTakeoutSummary(
        totalActivityRecords: 486,
        topSearchKeywords: const {
          '東京 五星飯店': 14,
          '桃園機場 貴賓室': 9,
          'iPhone 16 Pro 價格': 8,
          '商務艙 里程兌換': 7,
          'Uber 機場接送': 6,
          '高階降噪耳機': 5,
        },
        shoppingAndTravelSignals: const [
          '東京五星級飯店比價',
          '桃園機場貴賓室與商務艙搜尋',
          '旗艦手機與高階 3C 消費意圖',
          '跨夜即時叫車與外送紀錄',
        ],
        activeHourHistogram: const {
          0: 26,
          1: 18,
          2: 7,
          6: 4,
          7: 12,
          8: 22,
          9: 28,
          10: 24,
          11: 19,
          12: 34,
          13: 27,
          14: 18,
          15: 20,
          16: 22,
          17: 26,
          18: 31,
          19: 35,
          20: 38,
          21: 42,
          22: 47,
          23: 39,
        },
        locationPointCount: 1240,
        estimatedUniquePlaces: 19,
        parsedFiles: const ['MyActivity.json', 'Records.json'],
        parsedAtMs: now,
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _dnsSubscription?.cancel();
    if (_ownsDemoBridge && _demoBridge is MockNativeBridge) {
      _demoBridge.dispose();
    }
    super.dispose();
  }
}
