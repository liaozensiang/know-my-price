# Know My Price (`kmp`)

**100% 本機離線運算（Local-First）** 的 Android & iOS 雙平台隱私實驗室 App：檢視手機到底對 App 暴露了多少資訊，並從**「動態定價與個人化定價演算法」**的視角，產出可解釋的消費畫像與反追蹤報告。

---

## 核心功能模組

| 模組 | 說明 | Android | iOS |
| :--- | :--- | :---: | :---: |
| **模組 A：訊號與指紋實驗室** | Level 0 免權限（機型、電量、網路、語系、感測器、SHA-256 指紋與資訊熵）＋ Level 1 授權（GPS、Android 已安裝 App 類別與 `UsageStats` 作息） | 完整支援 | 完整支援（無 App 清單） |
| **模組 B：背景追蹤揭露** | 對照內建精簡版 Tracker Radar 資料庫，找出追蹤母公司與定價關聯 | 本機 **DNS-only `VpnService`**（僅路由 `10.0.0.2/32`，不影響一般流量） | 匯入系統內建 **App 隱私權報告 `.ndjson`**（精準歸因個別 App 與感測器存取） |
| **模組 C：科技巨頭檔案本機分析** | 離線解析 **Meta (FB/IG) JSON**（廣告興趣、Off-Meta 外部商家回傳、名單廣告商）與 **Google Takeout**（搜尋意圖、活躍時段、定位摘要），支援直接匯入 `.zip` | 完整支援 | 完整支援 |
| **模組 D：動態定價規則引擎 & 報告** | 輸出「消費力 / 當下急迫性 / 跨平台追蹤暴露度」三大評分、可查證證據鏈（Evidence Chain）、客製化反動態定價建議，並支援匯出 **HTML / Markdown** 報告 | 完整支援 | 完整支援 |

---

## 雙平台參考架構（Flutter + 極薄原生層）

```text
lib/
├── core/
│   ├── models/          # 跨模組共用不可變資料模型
│   ├── contracts/       # 服務層抽象介面（解耦 UI 與實作）
│   ├── platform/        # MethodChannel / EventChannel 橋接與 MockNativeBridge
│   ├── db/              # sqflite 本機 DNS 事件儲存
│   ├── tracker/         # 離線 Tracker Radar 網域比對引擎
│   ├── parsers/         # iOS .ndjson、Meta JSON（含 mojibake 修正）、Google Takeout 與 ZIP 解析
│   ├── scoring/         # SHA-256 裝置指紋 + 可解釋動態定價規則引擎
│   ├── report/          # 離線單檔 HTML / Markdown 報告產生器
│   └── demo/            # Demo 模式資料工廠
├── state/               # AppController (ChangeNotifier)
├── ui/                  # Theme & 純 Flutter CustomPaint 視覺化元件
└── features/            # 5 大頁面（總覽 / 訊號 / 追蹤 / 巨頭 / 報告）
android/                 # Kotlin: DeviceSignalCollector, DnsPacketParser, DnsMonitorVpnService, MainActivity
ios/                     # Swift: AppDelegate + SceneDelegate 原生訊號橋接與 Share Sheet 檔案接收
.github/workflows/       # build_android.yml & build_ios.yml（免費 macos-latest 雲端產出 unsigned .ipa）
```

詳細通訊契約請見 [docs/platform_channel_spec.md](docs/platform_channel_spec.md)。
Android 側載與 **iOS 免 Mac／3 分鐘 Sideloadly 裝機教學**（含 `.ndjson` / Meta / Google 資料下載步驟）請見 [docs/install_guide.md](docs/install_guide.md)。
