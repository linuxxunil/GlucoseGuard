# Tasks

## 1. 核心回推（ratio-estimation）

- [x] 1.1 在 `Packages/GlucoseCore/Sources/GlucoseCore/MealOutcomeCalculator.swift` 與 `DoseSuggester.swift` 的 `MealOutcome` 新增選填 `endMgdl`（4 小時後血糖，取 3.5–4.5 小時內最接近者，沒有則為空，舊資料容許缺欄位）；補充 `MealOutcomeCalculatorTests.swift`：有讀值時取最接近 4 小時者、區間外沒有讀值時為空、舊檔解碼，`swift test` 通過
- [x] 1.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/RatioEstimator.swift`：ICR 依餐別回推（可用、碳水>0、餐前 70–180、結果 70–180、單筆值碳水÷單位、中位數）、ISF 回推（無碳水、餐前高於目標至少 40、4 小時內無可能進食事件、最低≥70、單筆值為血糖差÷單位）、門檻 10／5、四分位距與信心、合理範圍 3–60／10–200，輸出估計、樣本數、四分位距、信心或「還差幾筆」；撰寫 `Tests/GlucoseCoreTests/RatioEstimatorTests.swift`：中位數正確、餐後偏高或偏低的餐不計入、餐前偏離不計入、樣本 7 筆只回報進度、離散度大時信心為低、剛達門檻信心不超過中、ICR 1.5 不輸出並提示、ISF 有進食事件的紀錄不計入、ISF 樣本不足維持無估計，`swift test` 通過

## 2. 比例來源與建議（ratio-adoption）

- [x] 2.1 在 `Packages/GlucoseCore/Sources/GlucoseCore/InsulinSettings.swift` 的 `RatioSource` 新增 `estimated`，`RatioSet` 新增選填 `estimateConfidence` 與 `adoptedAt`（舊檔容許缺欄位）與逐欄採用函式 `adopting(icr:confidence:at:)`、`adopting(isf:confidence:at:)`；補充 `InsulinSettingsTests.swift`：採用只改指定欄位並設來源與時間、舊檔解碼、往返不遺失，`swift test` 通過
- [x] 2.2 修改 `Packages/GlucoseCore/Sources/GlucoseCore/DoseSuggester.swift`：比例來源為 `estimated` 時，依據文字標示「資料推算的比例（未經醫師確認）」，信心不高於 `estimateConfidence`（缺值視為中）；補充 `DoseSuggesterTests.swift`：來源標示正確、信心被限制、低血糖與單次上限防護仍然生效、手填與醫師來源不受影響，`swift test` 通過
- [x] 2.3 新增 `Packages/GlucoseCore/Sources/GlucoseCore/RatioReviewPrompt.swift`：給定已採用時間與之後的可用餐，判斷是否提示重新檢視（新增可用餐 ≥10）；撰寫 `Tests/GlucoseCoreTests/RatioReviewPromptTests.swift`：9 筆不提示、10 筆提示、未採用過不提示，`swift test` 通過

## 3. App

- [ ] 3.1 修改 `GlucoseGuard/GlucoseGuard/Model/MealModel.swift` 與 `Model/` 新增必要輔助：提供 `ratioEstimates()`、`adoptICR(mealType:)`、`adoptISF()`、`shouldReviewRatios`；驗證：實機資料足夠時能取得估計，採用後設定頁的比例與來源更新
- [ ] 3.2 實作 `GlucoseGuard/GlucoseGuard/Views/RatioEstimateView.swift` 並在 `InsulinSettingsView.swift` 加入入口與過期提示：列出各餐別 ICR 與 ISF 的估計、樣本數、四分位距、信心與目前值，樣本不足顯示進度，逐項「採用」並以確認視窗列出將被取代的值，固定提示與醫療團隊討論，不使用警示顏色；驗證：資料不足、足夠、不合理三種狀態顯示正確，離開畫面不改任何比例
- [ ] 3.3 修改 `GlucoseGuard/GlucoseGuard/Views/SuggestionView.swift`：依據顯示「資料推算的比例（未經醫師確認）」；驗證：採用後取得建議，依據與信心標示正確，防護仍會擋下過低血糖

## 4. 文件與實機驗證

- [ ] 4.1 更新 `README.md`：說明比例估計的方法、限制（只反映過去有效的量）、如何採用與回到手填；確認步驟可照做
- [ ] 4.2 由使用者在累積足夠資料後實機檢視，回報：估計是否合理、與醫師設定的差異、採用流程是否清楚；結論寫入 `openspec/changes/add-ratio-estimation/findings.md`

## Workflow follow-up

- 與醫療團隊確認門檻（10／5 筆、70–180、離散度）。
- 使用後評估是否需要逐欄來源，或「醫師確認模式」（另案）。
- 完成後執行 `openspec archive add-ratio-estimation`。
