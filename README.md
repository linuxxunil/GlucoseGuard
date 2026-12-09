# 糖心・食刻（GlucoseGuard）

個人用 iOS App，從 Apple 健康讀取安耐糖（CGM）的血糖資料，目標是協助有效管理血糖。

目前是**探測版**：先確認安耐糖的血糖能否即時進入 Apple 健康、資料是否完整，再往「每餐紀錄與分析」發展。
規劃與規格用 [OpenSpec](https://github.com/Fission-AI/OpenSpec) 管理，位於 `openspec/`。

> 這個 App 目前不提供胰島素劑量建議。調整劑量前請與醫師或衛教師討論。

## 功能（探測版）

- 讀取最近 30 天的血糖，顯示目前血糖、趨勢、最近 24 小時曲線
- 資料過舊（預設超過 15 分鐘）時，詢問要打開安耐糖更新或手動輸入
- 診斷：各來源的筆數、間隔、缺口，以及安耐糖寫入「健康」的同步延遲
- 匯出診斷摘要（只有統計，不含血糖數值）

## 安裝到 iPhone

需求：Mac、Xcode 16 以上（含 iOS 元件）、一支 iPhone、Apple ID（免費帳號即可）。

```bash
git clone https://github.com/linuxxunil/GlucoseGuard.git
cd GlucoseGuard
open GlucoseGuard/GlucoseGuard.xcodeproj
```

1. 左側點專案 → TARGETS 的 **GlucoseGuard** → **Signing & Capabilities** → Team 選你的 Apple ID（Personal Team）。
2. 用傳輸線接上 iPhone，信任這部電腦；iPhone 的「設定 → 隱私權與安全性 → 開發者模式」要開啟。
3. 上方裝置選你的 iPhone，按 ⌘R。
4. 第一次開啟若被擋，到 iPhone「設定 → 一般 → VPN 與裝置管理」信任你的 Apple ID。
5. 開啟 App，在「健康」權限畫面允許讀取**血糖**。

免費 Apple ID 安裝的 App 每 7 天會失效，接上 Mac 再按一次 ⌘R 即可重新安裝。

## 建立「打開安耐糖」捷徑

1. 打開 iPhone 的「捷徑」App → 右上角 `+`。
2. 新增動作 → 搜尋「打開 App」→ 選 **安耐糖**。
3. 名稱改成 `打開安耐糖`（要與 App「設定」裡的捷徑名稱一致）。
4. 在 App 的「設定」按「測試捷徑」確認。

知道安耐糖的 URL Scheme 的話，也可以填在「設定」裡，不需要捷徑。

## 探測要觀察什麼

連續使用至少 3 天，到「設定 → 匯出診斷摘要」把摘要貼給開發者：

- 安耐糖的資料是否完整（每日筆數約 480、間隔中位數約 3 分鐘、缺口很少）
- 同步延遲：App 開著時，新讀數多久出現在「健康」（看「前景即時」的中位數與 P90）
- 打開安耐糖後，「健康」是否立即更新

## 開發

核心邏輯在 `Packages/GlucoseCore`，只依賴 Foundation，可在 macOS 或 Linux 測試：

```bash
cd Packages/GlucoseCore && swift test
```

HealthKit、畫面在 `GlucoseGuard/GlucoseGuard/`。專案使用 Xcode 的同步資料夾，新增 `.swift` 檔不需要改專案檔。

### 免費帳號的限制

專案預設不含 HealthKit 的 Background Delivery 權限（免費帳號可能無法簽名）。
因此 App 在背景時不會被喚醒；開著 App 時新讀數仍會即時更新，回到前景時會補上錯過的資料。

## 規格

```bash
openspec list            # 進行中的變更
openspec validate --all --strict
```

- `add-health-glucose-probe`：目前進行的探測版
- `add-glucose-cycle-tracker`：暫停中，待探測結論出來後，改以「餐」為單位重新規劃
