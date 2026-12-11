# Tasks

## 1. 月經紀錄與推估（cycle-tracking）

- [x] 1.1 新增 `Packages/GlucoseCore/Sources/GlucoseCore/PeriodRecord.swift`（`PeriodRecord`、驗證結束日不早於開始日與不重疊）並修改 `StoreSnapshot.swift`：`periods` 取代 `manualPeriodStarts`、`schemaVersion` 升為 2、讀到舊欄位時轉換；撰寫 `Tests/GlucoseCoreTests/PeriodRecordTests.swift` 並補充 `MealStoreFormatTests.swift`：結束日早於開始日被拒、重疊被拒、舊檔開始日轉為紀錄不遺失、新欄位往返，`swift test` 通過
- [x] 1.2 新增 `Packages/GlucoseCore/Sources/GlucoseCore/CycleProfile.swift`：首次設定（典型週期 18–60、月經天數 2–10、最近一次月經）、加權推估週期長度與月經天數（輸入值當 2 個週期、最近 6 個實際週期、只計 18–60 天）、規律性（全距 >7 天不規律、少於 3 個為未知）；撰寫 `Tests/GlucoseCoreTests/CycleProfileTests.swift`：無實際週期時等於輸入、兩個週期的加權（30 與 26、28 得 29）、超出範圍的週期不計、規律／不規律／未知，`swift test` 通過
- [x] 1.3 修改 `Packages/GlucoseCore/Sources/GlucoseCore/CycleSources.swift` 把月經紀錄展開成出血日（缺結束日用推估月經天數），並新增 `DosingPhase.swift`（五段分期、推估標示、超過推估長度為未知）；撰寫 `Tests/GlucoseCoreTests/DosingPhaseTests.swift`：28 天週期各段日數（1–5、6–12、13–15、16–21、22–28）、32 天週期、缺結束日、超過推估日為未知、目前週期標示推估、與 Health 出血日合併不重複，`swift test` 通過

## 2. 餐時與校正係數（cycle-meal-factor）

- [x] 2.1 新增 `Packages/GlucoseCore/Sources/GlucoseCore/CycleMealFactorEstimator.swift`：只用已確認的完整週期、良好餐條件、分期中位數 ÷ 濾泡中位數、門檻（3 個週期、各 5 筆）、上下限 0.9–1.2、差異 <5% 為 1、輸出進度；撰寫 `Tests/GlucoseCoreTests/CycleMealFactorEstimatorTests.swift`：1.32／1.20 得 1.10、2 個週期只輸出進度、1.35 受限為 1.2 並標示、差 3% 為 1、推估中週期的餐不計入、排卵期不足為 1，`swift test` 通過
- [x] 2.2 修改 `Packages/GlucoseCore/Sources/GlucoseCore/DoseSuggester.swift` 與 `InsulinSettings.swift`（或新增 `CycleDosingSettings`）：開關開啟時把當天分期係數乘在餐量與校正量（扣 IOB 前）、月經開始／超過推估日／未知時為 1、不規律時大於 1 的係數取中點、依據加註分期與係數；補充 `DoseSuggesterTests.swift`：未開啟不變、6 單位 ×1.1 後依刻度取整、月經開始為 1、低血糖與上限防護仍生效、不規律時係數減半，`swift test` 通過

## 3. 長效提前計畫（cycle-long-acting-plan）

- [x] 3.1 新增 `Packages/GlucoseCore/Sources/GlucoseCore/CycleLongActingPlanner.swift`：觸發條件（3 個週期、近 3 個中 2 個黃體晚期空腹比濾泡高 ≥20、規律、黃體晚期無夜間低血糖）、不成立但有差異時只提醒、基準劑量為本週期加量開始前最後一次劑量、加量期（推估黃體晚期前 3 天到推估月經前 3 天的前一天）、取消條件（夜間低血糖、空腹 <90、月經提早、超過推估日、生病標記，低血糖後本週期不再加量）；撰寫 `Tests/GlucoseCoreTests/CycleLongActingPlannerTests.swift`：28 天週期第 19–25 天加 1、第 26 天起回基準、不規律只提醒、2 個週期不觸發、加量第 2 天夜間 65 後回基準且本週期不再加、月經提早回基準，`swift test` 通過
- [x] 3.2 修改 `Packages/GlucoseCore/Sources/GlucoseCore/LongActingSuggester.swift` 合併週期計畫：相對基準合計增加不超過 2 單位、每日規則的低血糖保護優先、依據加註計畫狀態；補充 `LongActingSuggesterTests.swift`：計畫 +1 與每日 +2 合計上限 +2、每日規則判定低血糖時不加量、計畫關閉時行為不變，`swift test` 通過

## 4. App

- [ ] 4.1 修改 `GlucoseGuard/GlucoseGuard/Model/MealModel.swift` 與 `Model/ContextModel.swift`：月經紀錄增刪改、首次設定、兩個開關、當天分期與係數、長效計畫狀態，傳入建議計算；驗證：實機新增月經後分期與推估更新，開關關閉時建議不變
- [ ] 4.2 修改 `GlucoseGuard/GlucoseGuard/Views/ContextSettingsView.swift`：首次設定（典型週期、月經天數、最近一次月經）、月經紀錄列表（開始、結束、編輯、刪除、補結束日提示）；驗證：實機首次設定與編輯紀錄，重疊時顯示錯誤，舊手動開始日已轉為紀錄
- [ ] 4.3 新增 `GlucoseGuard/GlucoseGuard/Views/CycleDosingView.swift` 並從設定進入：顯示週期數、規律性、各分期係數與樣本、長效計畫觸發依據與進度、兩個開關與醫療提醒；驗證：資料不足、可估計、不規律三種狀態顯示正確
- [ ] 4.4 修改 `GlucoseGuard/GlucoseGuard/Views/SuggestionView.swift`、`LongActingLogView.swift` 與 `Services/LongActingReminder.swift`：依據顯示分期與係數、計畫狀態（加量第幾天、已回到基準、已取消原因），加量與減回開始日本地通知；驗證：實機開啟開關後依據正確、通知只在兩個日子出現
- [ ] 4.5 更新 `GlucoseGuard/GlucoseGuard/Views/ContextInsightsView.swift`：改用五段分期顯示比較；驗證：舊餐也能依日期計算五段分期

## 5. 文件與實機驗證

- [x] 5.1 更新 `README.md`：月經紀錄與首次設定、分期方式、係數與長效計畫的條件、上下限、取消規則、文獻與限制、如何關閉；確認步驟可照做
- [ ] 5.2 由使用者記錄至少 3 個完整週期後實機檢視，回報：分期是否符合體感、係數與空腹差是否合理、開啟後是否出現低血糖、提醒時間是否合適；結論寫入 `openspec/changes/add-cycle-dosing/findings.md`

## Workflow follow-up

- 與醫療團隊確認門檻（0.9–1.2、20 mg/dL、提前 3 天、3 個週期、7 天規律）。
- 歸檔順序：先 `add-meal-context`，再本變更，並調整主規格中「情境不影響建議」的文字。
- 完成後執行 `openspec archive add-cycle-dosing`。
