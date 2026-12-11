## Context

- 資料都在本機：餐紀錄、長效紀錄、設定與月經紀錄在 `StoreSnapshot`；血糖讀數由 `MealModel.reloadHistory()` 從 Health 讀入（目前有週期資料時約 200 天，否則從最早一餐或 10 天前開始）。
- 已有可重用的純邏輯：`MealOutcomeCalculator`／`MealOutcome`（餐後最低、最高、4 小時值）、`FastingDayBuilder`（每日空腹與夜間最低）、`RecordQualityEvaluator`、`RatioEstimator`、`ContextInsights`（含五段分期）、`CycleMealFactorEstimator`、`CycleLongActingPlanner`、`DiagnosticsSummary`（目前唯一的匯出，純文字經 `ShareLink`）。
- 主規格尚未歸檔，相關能力都在未歸檔的變更裡；本變更只讀取它們的結果。

## Goals / Non-Goals

**Goals:**
- 報告內容的計算全部放在 `GlucoseCore`，以 Linux `swift test` 驗證；App 只負責排版與輸出 PDF。
- PDF 為向量文字，可選取、可列印，A4 直式。

**Non-Goals:**
- 不做 CSV／原始資料匯出、不寄信、不上傳雲端、不和醫院系統串接。
- 不讓醫師在 App 內回填門檻（報告上的空白欄位由紙本或對話處理）。
- 不改變任何建議邏輯。

## Decisions

### 1. 兩層：`DoctorReport`（純資料）＋ App 排版
`GlucoseCore` 新增 `DoctorReportBuilder.build(input:) -> DoctorReport`，輸入期間、讀數、餐、長效、設定、結果與週期分析，輸出各區塊的數值與「資料不足」狀態（enum，而非字串）。App 再把 `DoctorReport` 排成頁面。
- 替代方案：在 SwiftUI 畫面內直接計算 → 無法在 Linux 測試，也讓 PDF 與預覽可能不一致。

### 2. CGM 指標採 2019 國際共識定義
- 範圍內時間等比例以「讀數筆數比例」計算（安耐糖間隔固定約 3 分鐘，筆數比例近似時間比例）。
- 資料完整度＝期間內讀數筆數 ×（讀數間隔中位數，上限 15 分鐘）÷ 期間總分鐘數，最多 100%；低於 70% 標示資料不足（共識建議 14 天內 ≥70%）。
- GMI（%）＝ 3.31 + 0.02392 × 平均血糖（mg/dL）；變異係數＝標準差 ÷ 平均。
- 低於 54 屬於低於 70 的一部分，分開列出；高於 250 同理。
- 替代方案：以時間加權（相鄰讀數間隔）→ 較精確但對缺口處理複雜，個人用途差異可忽略。

### 3. 每日分布：每小時百分位
依讀數的本地時間小時分 24 組，計算 5／25／50／75／95 百分位（線性內插）；少於 10 筆的小時回傳 nil，圖上留空。用 Swift Charts 畫面積帶與中位線，目標範圍以淡色帶表示。

### 4. 餐前胰島素的「照建議」判斷
有 `suggestedUnits` 的餐才計入：`|實際 − 建議| < 刻度 / 2` 視為照建議，否則依正負計入高於或低於；差異中位數只算偏離的餐。餐後結果使用既有 `MealOutcome.isInTarget(low:high:)`，低血糖次數用 `minMgdl < lowGlucoseThreshold`。只計入期間內的餐；「其他」餐別也列出。

### 5. PDF 產生：SwiftUI `ImageRenderer` 逐頁輸出到 PDF context
- 每頁是一個固定 A4（595×842 pt）的 SwiftUI 視圖，用 `ImageRenderer.render { size, draw in }` 寫進 `CGContext(pdf)`，保持向量文字。
- 分頁在 App 端以固定規則完成：封面＋設定、CGM 指標＋分布圖、餐前、比例、長效（每頁最多 31 列，90 天時分多頁）、週期、門檻清單。不做自動斷行分頁，避免依賴文字量測。
- 產生後寫入暫存目錄 `糖心報告_<起>_<訖>.pdf`，以 `ShareLink` 分享；預覽用 PDFKit `PDFView`。
- 替代方案：`UIGraphicsPDFRenderer` 手繪 → 圖表需重寫；`WKWebView` HTML 轉 PDF → 引入網頁排版且難測。

### 6. 門檻清單由程式常數產生
清單項目直接讀取 `CycleMealFactorParameters`、`CycleLongActingParameters`、`CycleProfile`、`InsulinSettings` 等實際值，避免報告與程式不一致。

### 7. 名稱只存在畫面狀態
封面名稱是報告畫面的 `@State`，不寫入 `StoreSnapshot` 或 `UserDefaults`。

## Risks / Trade-offs

- [90 天讀數量大（約 43,000 筆），在主執行緒計算可能卡頓] → 彙整在背景 `Task.detached` 執行，畫面顯示進度；百分位以一次排序完成。
- [Health 歷史只載入到 `reloadHistory()` 的範圍] → 產生報告前以期間起點重新載入讀數（與既有載入共用，取兩者較早者）。
- [ImageRenderer 對 Swift Charts 的 PDF 輸出在不同 iOS 版本可能有差] → 實機驗證；若圖表出現點陣化，退回把圖表以 2× 點陣嵌入。
- [醫師可能誤以為報告數字是醫療判斷] → 每頁醫療提示、比例來源明確標示「未經醫師確認」。

## Migration Plan

純新增功能，不改變儲存格式；移除只需刪除畫面入口。
