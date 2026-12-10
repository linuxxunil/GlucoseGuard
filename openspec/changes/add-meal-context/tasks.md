# Tasks

## 1. 週期階段核心（cycle-phases）

- [x] 1.1 將 `Packages/GlucoseCore/Drafts/ContextModels.swift` 與 `CycleAnalyzer.swift` 中需要的型別（`CyclePhase`、`TemperatureBand`、`FlowRecord`、`CycleInfo`、`DailyWeather`）與 `CycleAnalyzer` 整理到 `Packages/GlucoseCore/Sources/GlucoseCore/CycleModels.swift` 與 `CycleAnalyzer.swift`，不帶入與現有型別重複的 `GlucoseReading`、`GlucoseTargets`、`GlucoseUnit`、`InsulinDose` 等；撰寫 `Tests/GlucoseCoreTests/CycleAnalyzerTests.swift`：連續出血日為一次月經、兩次月經、只有一次時週期 28 天、相隔 90 天不計入平均、28 天週期各階段日數（月經 1–5、濾泡 6–12、排卵 13–15、黃體 16–28）、目前週期標示預估、紀錄之前與過久未記錄為未知，`swift build` 與 `swift test` 通過
- [x] 1.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/CycleSources.swift`：合併 Health 出血日與手動輸入的月經開始日為 `[FlowRecord]`，同一天去重，手動開始日視為週期開始；撰寫 `Tests/GlucoseCoreTests/CycleSourcesTests.swift`：只有手動、只有 Health、兩者同一天不重複、手動開始日使該日起算新的一次月經，`swift test` 通過

## 2. 氣溫核心（weather-context）

- [x] 2.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/OpenMeteo.swift`：組出請求網址（近期日期用預報服務的過去日期參數，較舊日期用歷史服務；經緯度四捨五入到小數兩位；只含日期範圍與每日平均、最高、最低氣溫欄位；自動時區）與解析回應為 `[DailyWeather]`（缺平均時以最高與最低平均代替、略過沒有任何氣溫的日子）；撰寫 `Tests/GlucoseCoreTests/OpenMeteoTests.swift`：網址只包含經緯度（25.0330 變 25.03）、日期與欄位、不含其他參數、範例回應解析、缺平均時代替、空回應與格式錯誤不當機，`swift test` 通過
- [x] 2.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/WeatherCache.swift`：以四捨五入後的位置與日期為鍵的快取、查詢某日氣溫、計算還缺哪些日期、依位置改變使用新的鍵；撰寫 `Tests/GlucoseCoreTests/WeatherCacheTests.swift`：命中快取不重複列為缺漏、換位置後視為缺漏、Codable 往返、舊位置的快取不影響新位置，`swift test` 通過

## 3. 餐情境核心（meal-context）

- [x] 3.1 在 `Packages/GlucoseCore/Sources/GlucoseCore/MealRecord.swift` 新增選填欄位 `cyclePhaseIsEstimate: Bool?`（容許缺欄位解碼）；在 `StoreSnapshot.swift` 新增 `manualPeriodStarts: [Date]` 與 `contextSettings`（氣溫開關、緯度、經度，預設台北且開啟），皆容許缺欄位；補充 `MealRecordTests.swift` 與 `MealStoreFormatTests.swift`：舊檔沒有新欄位仍可讀、新欄位往返不遺失，`swift test` 通過
- [x] 3.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/ContextResolver.swift`：給定日期、`CycleAnalyzer?` 與氣溫表，回傳階段、是否預估、氣溫；`backfill` 只填空欄位並只更新標示為預估的階段，不覆寫其他已有值；撰寫 `Tests/GlucoseCoreTests/ContextResolverTests.swift`：黃體期與 29°C 帶入、補記三天前依該日期、沒有週期資料時階段為空、離線時氣溫為空、之後補上氣溫、之後新增月經開始日補上階段、預估被實際值取代、已有值不被覆寫、可用性判斷不受情境欄位影響，`swift test` 通過

## 4. 情境比較核心（context-insights）

- [x] 4.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/ContextInsights.swift`：以每 10 g 碳水的單位（碳水大於 0）依餐別分開，分別依週期階段與氣溫區間分組，輸出中位數與樣本數，少於 5 筆的分組只輸出筆數；空腹血糖依該天階段分組並套用相同門檻；階段或氣溫未知的餐不計入對應分組；撰寫 `Tests/GlucoseCoreTests/ContextInsightsTests.swift`：中位數正確、3 筆不顯示且回報筆數、5 筆顯示、階段未知仍可進氣溫分組、各餐別分開、空腹依階段分組、碳水為 0 的餐不計入，`swift test` 通過

## 5. App 資料來源

- [ ] 5.1 實作 `GlucoseGuard/GlucoseGuard/Services/CycleHealthStore.swift`：只讀取 `HKCategoryType(.menstrualFlow)`，出血值（排除「無」）轉成 `FlowRecord` 並保留週期開始標記，授權獨立請求；驗證：在實機授權後，Health 中的月經紀錄能轉成週期階段；拒絕授權時 App 其他功能正常
- [ ] 5.2 實作 `GlucoseGuard/GlucoseGuard/Services/LocationProvider.swift`（CoreLocation，只在使用者觸發時取得一次，結果四捨五入到小數兩位）並在 `GlucoseGuard/Info.plist` 加入 `NSLocationWhenInUseUsageDescription`；驗證：實機按「使用目前位置」會出現授權，拒絕後保留原位置並提示手動輸入，沒有任何背景定位
- [ ] 5.3 實作 `GlucoseGuard/GlucoseGuard/Services/WeatherService.swift`：用 `OpenMeteo` 組網址、以 `URLSession` 請求、快取存於 Application Support 的 JSON；氣溫關閉時不發出任何請求，失敗時使用快取；驗證：實機取得今天與一個月前的氣溫並與氣象網站大致相符，關閉氣溫後以代理或離線確認沒有請求，離線時記錄流程照常

## 6. App 整合與畫面

- [ ] 6.1 實作 `GlucoseGuard/GlucoseGuard/Model/ContextModel.swift`（整合週期、氣溫、位置與設定）並修改 `GlucoseGuard/GlucoseGuard/Model/MealModel.swift`：記錄餐時依該餐日期帶入階段與氣溫、App 啟動與回到前景時執行 `backfill`、資料有變化才寫檔；驗證：實機記錄一餐後餐詳細畫面有階段與氣溫，離線記錄後有網路時氣溫被補上
- [ ] 6.2 實作 `GlucoseGuard/GlucoseGuard/Views/ContextSettingsView.swift` 並在 `SettingsHomeView.swift` 加入入口：月經資料來源狀態與授權按鈕、手動新增與刪除月經開始日、氣溫開關、目前位置與手動經緯度；驗證：實機操作各項設定，關閉氣溫後新餐的氣溫為空
- [ ] 6.3 更新 `GlucoseGuard/GlucoseGuard/Views/MealDetailView.swift`：顯示週期階段（預估時標示「預估」）與氣溫；驗證：預估與實際兩種狀態的顯示正確
- [ ] 6.4 實作 `GlucoseGuard/GlucoseGuard/Views/ContextInsightsView.swift` 並在 `MealListView.swift` 加入入口：依餐別顯示週期階段與氣溫區間的中位數與樣本數、空腹血糖依階段、樣本不足顯示「資料還不夠（N / 5）」、固定標示「描述，不代表因果」並提示與醫療團隊討論、全部使用同一樣式不用警示顏色；驗證：以不同資料量檢查顯示，確認比較結果不影響任何劑量建議

## 7. 文件與實機驗證

- [ ] 7.1 更新 `README.md`：說明情境功能（月經資料來源與手動備援、氣溫與位置的隱私、如何關閉）、情境比較的意義與限制；確認步驟可照做
- [ ] 7.2 由使用者在實機使用至少 2 週，回報：月經資料是否讀到、氣溫是否合理、補上流程是否正確、比較畫面是否看得懂；結論寫入 `openspec/changes/add-meal-context/findings.md`

## Workflow follow-up

- 使用者確認月經資料來源後，決定手動備援是否需要更醒目的入口。
- 資料累積後，與醫療團隊討論是否讓情境影響建議（另案，不在本變更）。
- 暫停中的 `add-glucose-cycle-tracker` 已由本變更與 `add-meal-log` 取代，由使用者決定何時移除。
- 完成後執行 `openspec archive add-meal-context`。
