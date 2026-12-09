# Design

## Context

全新專案，沒有既有程式碼（動機見 proposal.md）。限制：

- Apple Health 只能由原生 iOS App 透過 HealthKit 存取，網頁或伺服器都無法直接讀取，因此必須做成 iOS App。
- 開發環境不一定有 Mac：分析邏輯要能在沒有 iOS SDK 的環境中測試。
- 血糖儀可能是 CGM（每 1–15 分鐘一筆）或指尖血糖機（一天數筆），兩者都要能用。
- 胰島素資料不一定存在於 Apple Health（許多血糖儀只寫血糖）。

## Goals / Non-Goals

**Goals:**
- 分析邏輯與平台完全分離，可單元測試。
- 所有資料只在裝置上處理，無帳號、無後端。
- 開 App 時一次載入分析期間資料並在記憶體中計算，90 天 CGM（約 26,000 筆）也要在 1 秒內完成。

**Non-Goals:**
- 不做劑量計算機或處方式建議（見 context-analysis 的安全規範）。
- 不使用基礎體溫判斷排卵；「氣溫」指戶外氣溫。基礎體溫可作為後續變更。
- 不做背景同步、推播通知、Apple Watch、小工具（之後的變更再加）。
- 不持久化 Health 資料於 App 內（每次從 Health 讀取，只快取氣溫）。

## Decisions

### 1. 兩層結構：`GlucoseCore` Swift Package ＋ App 目標
- `Packages/GlucoseCore`：模型、`CycleAnalyzer`、`GlucoseAnalyzer`，只 import Foundation。
- `App/`：HealthKit、CoreLocation、Open-Meteo、SwiftUI 畫面，把 HealthKit 樣本轉換成 Core 的模型。
- 替代方案：全部放在 App 內 → 無法在 Linux／CI 以 `swift test` 測試，且 HealthKit 型別會滲入分析邏輯。

### 2. 用 XcodeGen 產生專案
- `project.yml` 是唯一專案設定來源，`.xcodeproj` 不進版控。
- 替代方案：手寫 `.pbxproj` → 難以審查與合併；Swift Package 直接當 App → 無法設定 HealthKit entitlement 與 Info.plist。

### 3. 每日彙總（DailySummary）作為分析單位
- 所有分組、相關性、類似情境都以「天」為單位，避免 CGM 與指尖血糖機讀數密度不同造成權重偏差（CGM 一天 288 筆不會壓過指尖血糖機的日子）。
- TIR 以讀數筆數計算：對 CGM 等同時間比例；對指尖血糖機是近似值（在說明中註明）。
- 沒有胰島素紀錄的日子視為「無資料」而非 0，避免拉低平均。

### 4. 週期階段採日曆法估算
- 由出血日分群（間隔 >7 天為新月經，或 HealthKit 的 cycle-start 標記），排卵日 = 週期長度 − 14。
- 替代方案：用基礎體溫或排卵試紙判斷 → 更準，但需要使用者有記錄，列為非目標。
- 誤差：週期不規則者排卵期可能偏移數天，因此排卵期只取 ±1 天，且已發生的週期使用實際長度。

### 5. 氣溫來源：Open-Meteo
- archive API 提供歷史每日平均（約延遲 5 天）；forecast API 加 `past_days=7` 補最近幾天與今天。兩者合併，archive 優先。
- 快取：以「四捨五入兩位的經緯度」為 key，存 JSON 於 Application Support；重新整理時只補抓快取缺少的日期。
- 替代方案：WeatherKit → 需要付費開發者帳號 entitlement 與 JWT 設定，歷史資料也有限制；Open-Meteo 免金鑰、可直接用。

### 6. 解讀規則（insight）採固定門檻
- 血糖差 ±15 mg/dL、胰島素差 ±10%、低血糖差 +2 個百分點、最少 5 天。低血糖優先判斷（安全優先）。
- 替代方案：迴歸模型 → 個人資料量（幾十天）太少，容易過度擬合且難以向使用者解釋。

### 7. 類似情境以「控制分數」挑出最佳日
- 控制分數 = TIR − 2 × 低血糖比例；取前三分之一（至少 2 天）。用「過去實際用量」呈現，不換算成今日建議。

### 8. 狀態管理
- `@Observable` 的 `AppModel`（@MainActor）持有原始資料與 `AnalysisReport`；設定以 `@AppStorage` 存於 UserDefaults。
- HealthKit 查詢用 async `HKSampleQueryDescriptor`，四種資料並行讀取。

## Risks / Trade-offs

- [週期階段為估算] → 畫面標示「預估」，分析頁說明估算方式；排卵期窗口很窄以減少誤分。
- [單一位置套用整段期間，出差／旅行時氣溫不準] → 設定頁說明；之後可改為依 Health 的位置或手動標記。
- [指尖血糖讀數少、TIR 不精確] → 每日彙總顯示讀數筆數；說明文字註明。
- [資料不足時結論不穩] → 少於 5 天不解讀；類似情境少於 4 天不顯示數字；所有數字附天數。
- [使用者把歷史用量當成處方] → 規格強制使用描述語氣與醫療提示（context-analysis）。
- [HealthKit 無法在模擬器取得真實資料] → 提供 DEBUG 用的示範資料產生器，以便在模擬器檢視畫面。
- [無法在 Linux 編譯 iOS 目標] → Core 用 `swift test` 驗證；App 目標需在 Mac 上用 Xcode 建置。

## Migration Plan

新專案，無遷移。安裝步驟：`brew install xcodegen` → `xcodegen generate` → 在 Xcode 設定 Team 後安裝到 iPhone。

## Open Questions

- 目前使用的血糖儀型號與同步頻率（影響 TIR 說明文字，不影響架構）。
- 是否有使用胰島素筆／幫浦會自動寫入 Apple Health（若有，可省去手動記錄）。
