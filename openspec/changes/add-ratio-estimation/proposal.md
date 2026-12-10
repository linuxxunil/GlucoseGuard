# Proposal

## Why

使用者沒有固定的 ICR（每單位涵蓋幾克碳水）與 ISF（每單位降多少血糖），目前建議的第二順位依據是「相似歷史餐的中位數」，第三順位是由每日總劑量推算的粗略起始值。資料累積到每餐別 10 筆可用紀錄後，已經有足夠材料回推「你實際上有效的」比例，讓建議從單純的歷史中位數進到有明確數字、可以拿去與醫師討論的比例。這是四階段計畫的第三階段，現在 `add-meal-log` 已經在收集所需資料。

## What Changes

- 新增比例回推：依餐別，從「結果落在目標範圍內」且可用的餐，回推實際有效的 ICR；從單純修正劑量（沒有碳水）回推 ISF。
- 每個估計值附樣本數、範圍（四分位距）與信心；樣本不足時不輸出數值，只顯示還差幾筆。
- 新增「比例估計」畫面：顯示估計值、依據、與目前使用中比例的差異，並提示與醫療團隊討論。
- 使用者可以逐項按「採用」，把估計值存成該餐別的比例（來源標示為「資料推算」，與使用者手填、醫師確認區分）；不會自動套用。
- 餐時建議的依據新增「資料推算的比例」，沿用同樣的硬性防護與信心標示。
- 不使用月經週期與氣溫（`add-meal-context`）調整估計，維持純描述。

## Capabilities

### New Capabilities
- `ratio-estimation`: 從歷史餐與修正劑量回推各餐別的 ICR 與 ISF，含樣本門檻、離散度與信心。
- `ratio-adoption`: 顯示估計、由使用者逐項採用並標示來源，採用後的比例進入餐時建議。

### Modified Capabilities

（無：主規格目前尚未歸檔，與 `add-meal-log` 的 `insulin-settings`、`dose-suggestion` 的關係寫在設計。）

## Impact

- `Packages/GlucoseCore`：新增 `RatioEstimator.swift`；`InsulinSettings.swift` 的 `RatioSource` 新增 `estimated`；`DoseSuggester.swift` 的依據文字處理新來源；`MealOutcomeCalculator.swift` 可能新增 4 小時後血糖。
- App：新增 `RatioEstimateView.swift`，入口放在 `InsulinSettingsView`；`SuggestionView` 顯示新來源。
- 資料檔：`RatioSet.source` 新值向前相容（舊檔不受影響）。
- 無新權限、無網路請求。
