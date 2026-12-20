# Know My Price 安裝與資料匯入指南

> **隱私原則**：Know My Price 所有裝置特徵評估、DNS 追蹤器偵測與資料匯入解析皆於**本機離線完成**，不會將您的個人資料、定位或匯出檔案上傳至任何伺服器。

---

## 一、Android 安裝與權限設定指南

### 1. 下載並安裝 `KnowMyPrice-release.apk`
1. 前往本專案的 GitHub 頁面 → 點選上方 **Actions** → 選擇最新一次成功的 **Build Android Release APK** 執行紀錄。
2. 在頁面下方的 **Artifacts** 區塊下載 `KnowMyPrice-release.apk`（若下載為 `.zip`，請先解壓縮取得裡面的 `KnowMyPrice-release.apk`）。
3. 將 APK 傳送至 Android 手機並點擊安裝：
   - 若系統提示「為了安全起見，您的手機目前不允許安裝來自這個來源的未知應用程式」，請點選「設定」→ 開啟「允許來自此來源的應用程式」→ 返回即可完成安裝。

### 2. 開啟「本機 DNS VPN 即時監測」
Know My Price 使用 Android 原生 `VpnService` 建立**純本機、僅處理 DNS 查詢**的虛擬通道，用來即時辨識手機背景連線到哪些商業追蹤器（如廣告聯播網、資料仲介商）：
1. 開啟 Know My Price，進入「DNS 追蹤監測」頁面，點擊「開啟監測」。
2. 系統會跳出「連線要求」確認視窗，點擊「確定」授權建立本機 VPN。
3. 監測運作期間，狀態列右上角會出現鑰匙（VPN）圖示；所有一般網頁與 App 流量皆直接走原本網路，**不會經過外部 VPN 伺服器**，隨時可於 App 內一鍵關閉。

### 3. 處理 Android「私人 DNS（Private DNS）」設定
部分 Android 手機預設開啟「自動」或自訂「私人 DNS（DNS-over-TLS）」，這會讓系統直接加密送出 DNS 查詢，導致本機 DNS 監測模組看不到任何網域紀錄：
1. 若 App 偵測到您的私人 DNS 為 `strict` 或 `opportunistic`（或監測啟動後一直沒有抓到紀錄），請點擊 App 內的「開啟網路設定」，或手動前往：
   - **設定 → 網路與網際網路（或連線 → 更多連線設定）→ 私人 DNS**
2. 暫時切換為 **「關閉」**，再返回 Know My Price 進行追蹤監測實驗。
3. 實驗完成後，建議回到同一頁面將私人 DNS 恢復為原本設定（如「自動」）。

### 4. 開啟「使用情況存取權（Usage Access）」（選用，進階分析）
授權後，Know My Price 能在分析時結合您最近 24 小時的 App 活躍類型（如叫車、外送、理財、電商等商業標籤）與 DNS 追蹤事件的前景來源推斷：
1. 在 App 中點擊「開啟使用情況存取權」，或手動前往：
   - **設定 → 應用程式 → 特殊應用程式存取權 → 使用情況存取權**
2. 在清單中找到 **Know My Price**，將「允許使用情況存取權」開啟。
3. 若暫時不開啟，App 仍可正常運作（僅跳過活躍 App 類型分析）。

---

## 二、iOS 零 Mac 側載安裝指南（3 分鐘免 Xcode、免 sudo）

沒有 Mac 也完全沒問題！您可以直接用 GitHub Actions 雲端編譯出未簽章的 `.ipa`，再用 **Sideloadly**（支援 Windows 與 macOS）透過免費 Apple ID 在 3 分鐘內裝進自己的 iPhone。

### 步驟 1：由 GitHub Actions 雲端產出 `KnowMyPrice-unsigned.ipa`
1. 將程式碼推送至 GitHub 的 `main` 分支（或直接前往 GitHub 專案頁面的 **Actions → Build iOS Unsigned IPA → Run workflow** 手動觸發）。
2. 等待約 5–8 分鐘編譯完成。
3. 在該次執行的 **Artifacts** 區塊下載 `KnowMyPrice-unsigned.ipa` 並解壓縮取得 `.ipa` 檔案。

### 步驟 2：使用 Sideloadly 進行側載（Windows / macOS 皆適用）
> 無需購買付費 Apple 開發者帳號（免費 Apple ID 即可）、免安裝 Xcode、免系統管理員（sudo）設定。

1. 在電腦下載並安裝 **[Sideloadly](https://sideloadly.io/)**（Windows 使用者請同時確保已安裝 Apple 官方版 iTunes 與 iCloud，非 Microsoft Store 版）。
2. 用 USB 傳輸線將 iPhone 連接至電腦，並在 iPhone 上點選「信任這部電腦」。
3. 開啟 Sideloadly：
   - 將剛剛下載的 `KnowMyPrice-unsigned.ipa` 拖進左側 IPA 圖示區。
   - 確認 `iDevice` 欄位已顯示您的 iPhone。
   - 在 `Apple ID` 欄位輸入您的免費 Apple ID。
   - 點擊 **Start**（首次使用需輸入 Apple ID 密碼與雙重認證 6 位數驗證碼，此認證僅送往 Apple 伺服器申請個人開發簽章）。
4. 顯示 **Done.** 後，iPhone 主畫面即會出現 **Know My Price** 圖示。

### 步驟 3：在 iPhone 上啟用「開發者模式」與信任憑證
首次安裝個人側載 App 需完成以下兩項 iOS 安全確認：
1. **信任個人開發者憑證**：
   - 前往 **設定 → 一般 → VPN 與裝置管理**
   - 在「開發者 App」下方點擊您的 Apple ID → 點選 **「信任」** 並再次確認。
2. **開啟開發者模式（iOS 16 以上必要）**：
   - 前往 **設定 → 隱私權與安全性 → 開發者模式**
   - 開啟「開發者模式」→ 依提示重新開機 → 重開機後輸入解鎖密碼並點擊「開啟」。
3. 完成後即可正常開啟 **Know My Price**！

### 步驟 4：7 天續簽注意事項與 SideStore 進階技巧
- **為什麼會有 7 天限制？** Apple 規定免費個人 Apple ID 簽署的 App 有效期為 **7 天**，到期後點開 App 會閃退（**資料不會遺失**，只需重新簽署覆蓋即可繼續使用）。
- **最省力續簽方式 A（Sideloadly Wi-Fi 自動續簽）**：
  - 只要電腦與 iPhone 連上同一個 Wi-Fi，Sideloadly 會在背景自動幫您續簽，不必每次插線。
- **最省力續簽方式 B（SideStore 免電腦續簽）**：
  - 若想完全脫離電腦，可先安裝 **[SideStore](https://sidestore.io/)**（搭配本機 WireGuard 設定檔），之後只要在 iPhone 上打開 SideStore 點一下「Refresh All」，即可直接在手機上完成續簽。

---

## 三、外部資料匯出與匯入分析指南

Know My Price 支援直接匯入三大來源的官方匯出檔案，幫您把「商業演算法實際看見的你」完整攤開在陽光下：

### 1. iOS「App 隱私權報告」（`.ndjson`）
由於 iOS 系統限制第三方 App 無法像 Android 直接擷取全機 DNS，**App 隱私權報告**是最準確的官方追蹤紀錄來源：
1. **開啟紀錄**：前往 iPhone **設定 → 隱私權與安全性 → App 隱私權報告** → 點選「開啟 App 隱私權報告」。
   - *建議先正常使用手機數小時至 2–3 天，累積足夠的 App 網路連線紀錄。*
2. **直接分享給 Know My Price**：
   - 回到 **App 隱私權報告** 頁面，滑動到最下方，點擊 **「輸出 App 隱私權報告」**。
   - 在跳出的 iOS 分享選單中，直接點選 **Know My Price**（或先選「儲存到檔案」，再於 Know My Price 內點擊「匯入檔案」選擇該 `.ndjson` 檔）。
3. Know My Price 會自動於本機解析您各個 App 曾連線的第三方追蹤網域，並對照內建追蹤器資料庫估算商業價值。

### 2. Meta（Facebook / Instagram）個人資料 JSON
1. 開啟 Facebook 或 Instagram → **設定 → 帳號管理中心 → 你的資訊和權限 → 下載你的資訊**。
2. 點選「下載或移轉資訊」→ 選擇要匯出的帳號 → 選取 **「特定類型的資訊」**（或全部），建議至少勾選：
   - **廣告資訊（Ads information）**
   - **你在 Meta 技術以外的動態（Your activity off Meta technologies）**
3. **關鍵設定**：格式務必選擇 **JSON**（**切勿選擇 HTML**），媒體畫質選「低」以加快產出速度。
4. 收到下載通知後取得 `.zip` 壓縮檔，您可以直接把整個 `.zip` 匯入 Know My Price，或解壓縮後單獨匯入以下核心檔案：
   - `ads_interests.json` — Meta 幫您貼上的商業廣告興趣標籤
   - `your_activity_off_meta_technologies.json` — 哪些站外網站與 App 透過 Pixel / SDK 將您的行為回傳給 Meta
   - `advertisers_using_your_activity_or_information.json` — 上傳過您的名單或利用您的資料投放精準廣告的廣告主清單

### 3. Google Takeout 資料匯出
1. 前往 **[takeout.google.com](https://takeout.google.com/)** 並登入您的 Google 帳號。
2. 先點擊 **「取消全選」**，避免下載過大的雲端硬碟或相簿檔案。
3. 勾選 **「我的活動（My Activity）」**（建議點開「多種格式」確認活動紀錄格式設為 **JSON**，並可只勾選搜尋、YouTube、購物、廣告等子項目以縮小檔案體積）。
4. 點選「下一步」→ 選擇匯出為 `.zip` → 下載完成後，直接於 Know My Price 匯入 `.zip` 或其中的 JSON 檔案進行本機剖析。

---

## 四、常見問題排查

- **iOS 分享選單中沒看到 Know My Price？**
  - 請先點選「儲存到檔案」，接著打開 Know My Price → 前往「匯入報告」頁面 → 透過檔案選擇器選取該 `.ndjson` / `.json` / `.zip` 檔案即可。
- **Android 開啟 DNS VPN 後依然顯示 0 筆紀錄？**
  - 請確認系統的 **私人 DNS** 已暫時設為「關閉」，並確認沒有其他 VPN App 同時佔用 VPN 通道（Android 同一時間僅允許一個 VPN 服務運作）。
- **我的資料會被上傳嗎？**
  - 不會。Know My Price 沒有後端資料蒐集伺服器，所有 `.ndjson`、Meta JSON、Google Takeout 與裝置訊號分析皆在您的手機本機完成。
