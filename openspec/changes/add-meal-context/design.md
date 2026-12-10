# Design

## Context

動機與範圍見 `proposal.md`。現況：

- `add-meal-log` 的 `MealRecord` 已有 `cyclePhase: String?` 與 `temperatureC: Double?` 兩個空欄位，儲存格式以 `schemaVersion` 管理並容許缺欄位。
- 先前暫停的變更留下可沿用的草稿：`Packages/GlucoseCore/Drafts/CycleAnalyzer.swift`（週期重建與階段推算）與 `ContextModels.swift`（`CyclePhase`、`TemperatureBand`、`FlowRecord`、`DailyWeather`、`CycleInfo`）。草稿以「天」為單位，需調整為可被餐使用，且草稿內還有與現行 `GlucoseCore` 重複的型別，不可整份搬回。
- `RecordQualityEvaluator`、`FastingDayBuilder` 已能判斷哪些餐可用、哪些日子是有效的空腹日，比較功能直接使用它們。
- 目前 App 只向 Health 請求血糖讀取，沒有月經讀取、定位或對外網路請求。
- 免費 Apple ID 簽署可以使用 HealthKit 讀取與定位。

## Goals / Non-Goals

**Goals:**
- 每一餐自動帶入週期階段與氣溫，使用者不需要額外輸入。
- 缺資料時記錄流程完全不受影響，之後可自動補上。
- 提供只描述、有樣本門檻的比較，讓使用者能看見自己的資料。
- 位置與資料揭露降到最低，月經資料不離開手機。

**Non-Goals:**
- 讓情境影響劑量建議；這需要足夠資料與醫療團隊的意見，另案處理。
- 懷孕、更年期、避孕藥等特殊狀態的週期推算。
- 氣溫以外的環境因素（濕度、日照）或身體因素（睡眠、體溫）。
- 逐小時氣溫（本變更只用每日平均）。

## Decisions

### 1. 沿用草稿，但只搬需要的型別

將 `CyclePhase`、`TemperatureBand`、`FlowRecord`、`CycleInfo`、`DailyWeather` 與 `CycleAnalyzer` 整理成 `Packages/GlucoseCore/Sources/GlucoseCore/` 下的 `CycleModels.swift` 與 `CycleAnalyzer.swift`，並移除草稿中與現行型別重複的 `GlucoseReading`、`GlucoseTargets`、`GlucoseUnit`、`InsulinDose`、`InsulinKind`、`CarbEntry`、`DailySummary`。`GlucoseAnalyzer.swift` 以「天」為單位的分析不再需要，留在 `Drafts/`。

替代方案：整份重寫。不選，因為草稿的週期推算邏輯已有明確規則且與規格一致，重寫只會增加出錯機會。

### 2. 餐紀錄的情境欄位

`MealRecord.cyclePhase` 保存 `CyclePhase` 的 raw value，新增選填欄位 `cyclePhaseIsEstimate: Bool?` 表示該階段是否為預估；`temperatureC` 保存當天平均氣溫。新欄位走既有的容許缺欄位解碼，舊檔不需遷移，`schemaVersion` 不變。

純邏輯放在 `ContextResolver`：給定日期、`CycleAnalyzer?` 與每日氣溫表，回傳階段、是否預估與氣溫；另提供 `backfill(meals:...)`，只填空欄位，並只更新標示為預估的階段，不覆寫其他已有值。

### 3. 氣溫：每日平均、Open-Meteo、粗略位置

使用每日平均氣溫（與先前草稿一致，補記過去的餐也能取得同樣口徑的值），不用逐小時值。資料來源為 Open-Meteo（免金鑰）：近期日期使用預報服務的過去日期參數，較舊日期使用歷史服務（歷史資料有數日延遲）。純邏輯負責組出請求網址與解析回應，網路請求與快取在 App 端。

隱私：網址只含四捨五入到小數兩位的經緯度（約一公里）、日期範圍與要求的欄位；不含任何健康資料、餐紀錄或識別資訊；使用者可關閉整個功能。回應格式與端點在實作時以實際回應驗證，並用固定的範例回應寫解析測試。

替代方案：取得逐小時氣溫、使用系統 WeatherKit。逐小時對現階段沒有明顯好處；WeatherKit 需要付費開發者帳號。

### 4. 位置：一次性、使用者觸發

位置只在使用者按下「使用目前位置」時以 CoreLocation 取得一次（使用 App 期間的權限），之後只保存四捨五入後的座標；不做背景定位、不追蹤移動。預設台北，也可手動輸入。位置改變只影響之後取得的氣溫，不改寫已存的餐紀錄。

### 5. 週期資料來源：Health 優先，手動備援

由新的 `CycleHealthStore` 讀取 `HKCategoryType(.menstrualFlow)`：出血值（排除「無」）視為出血日，metadata 的週期開始標記保留。月經讀取是額外的 Health 授權，會再顯示一次授權畫面。使用者拒絕或沒有資料時，可在設定手動新增月經開始日，保存在 `StoreSnapshot` 的新欄位（缺欄位時為空）。兩個來源合併後交給 `CycleAnalyzer`，同一天去重。

假設：使用者的月經紀錄在 Apple 健康中。若不是，手動輸入的備援就是主要來源，不影響其餘設計。

### 6. 補上缺漏的情境

App 啟動、回到前景與新取得氣溫或月經資料後，執行 `backfill`：對缺欄位的餐補上，預估階段在可得實際推算時更新。只在資料有變化時寫檔。

### 7. 比較：描述性、有門檻、不影響建議

`ContextInsights`（純邏輯）輸入「可用的餐紀錄」（由 `RecordQualityEvaluator` 篩出）、每餐的階段與氣溫、與 `FastingDay` 清單，輸出各餐別、各分組的中位數與樣本數；樣本少於 5 筆的分組只回報筆數。指標為「每 10 g 碳水實際施打的單位」（碳水大於 0 才計入）。空腹血糖依該天的週期階段分組。比較結果不輸入 `DoseSuggester` 或 `LongActingSuggester`。畫面全部用同一樣式，不使用警示顏色，並固定標示「描述，不代表因果」。

### 8. 設定與畫面

新增「情境」設定頁（位於設定分頁）：月經資料來源狀態與授權按鈕、手動月經開始日清單、氣溫開關、位置（目前位置或手動輸入）。餐詳細畫面顯示階段（含預估標示）與氣溫。餐點分頁加入「情境比較」入口。

## Risks / Trade-offs

- **週期階段只是常見的近似** → 介面標示為估計，預估值有明確標籤，且不用於劑量建議。
- **樣本太少時容易過度解讀** → 每組至少 5 筆才顯示數字，其餘只顯示筆數；全程標示「不代表因果」。
- **月經資料屬敏感資料** → 只在本機使用，不上傳；Health 讀取為唯讀；備份檔不另外輸出。
- **對外網路請求揭露大致位置** → 只送小數兩位的座標與日期，使用者可關閉；預設位置為台北，不需定位也能運作。
- **Open-Meteo 服務變更或不可用** → 離線與失敗時使用快取、欄位留空並稍後補上，記錄流程不受影響；解析測試使用固定範例回應。
- **時區與日期對齊** → 以手機當前時區的日曆日為準，請求使用自動時區，解析時以回應的日期字串對應日曆日。
- **新增 Health 授權畫面可能讓使用者困惑** → 在情境設定頁說明為何需要，使用者可只使用手動輸入。

## Migration Plan

- 新欄位皆為選填，舊的 `store.json` 不需遷移；舊餐紀錄在資料可得時由補上流程填入。
- 回滾：移除情境設定入口與補上流程，欄位保留為空即可回到 `add-meal-log` 的行為。
- 本變更不修改任何建議邏輯，因此不影響已驗證的劑量行為。

## Open Questions

- 使用者的月經資料是否已在 Apple 健康中（影響手動備援的重要性，可在使用後確認）。
- 氣溫區間的切點是否符合台灣體感（沿用草稿的 15／22／28°C，可在實際資料出現後調整）。
- 是否在資料足夠後讓情境影響建議（另案，需與醫療團隊討論）。
