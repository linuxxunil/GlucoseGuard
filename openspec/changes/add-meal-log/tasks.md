# Tasks

## 1. 安全原則修訂

- [x] 1.1 修訂 `openspec/config.yaml` 的安全原則：由「不得輸出應該打幾單位」改為「可以建議劑量，但必須附依據與信心、受硬性防護限制、由使用者確認、不自動施打，並提示與醫療團隊討論」；`context` 中「以餐為單位」的描述保留；同時把 `context` 的 App 顯示名稱由「守護血糖」改為「糖心」（副標題「食刻」）。驗證：`openspec validate add-meal-log --strict` 仍通過，且 config 內不再有舊的禁止句

## 2. 核心資料模型（meal-record、insulin-settings）

- [x] 2.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/MealRecord.swift`：`MealRecord`（單位、時間、碳水、餐前血糖快照含來源與趨勢、建議值與實際值、餐別、備註、照片檔名、使用者標記、選填的經期階段與氣溫）、`MealType`，皆 Codable；撰寫 `Tests/GlucoseCoreTests/MealRecordTests.swift`：最小紀錄（單位 + 時間）可建立、缺單位被拒、Codable 往返不遺失欄位，`swift test` 通過
- [x] 2.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/MealTypeResolver.swift`：依時間窗判斷餐別（5–10 早、10–15 午、16–21 晚、其餘其他，時間窗可設定）；撰寫 `Tests/GlucoseCoreTests/MealTypeResolverTests.swift`：各時段、邊界 10:00 與 15:00、自訂時間窗，`swift test` 通過
- [x] 2.3 實作 `Packages/GlucoseCore/Sources/GlucoseCore/InsulinSettings.swift`：產品與筆型目錄（至少 NovoRapid Penfill 3 mL、Tresiba、常見 Novo Nordisk 筆型與「不確定」）、最小刻度、單次上限、DIA、分餐別的 ICR/ISF/目標血糖（可為空）、長效調整上限；內建值註明資料來源與查證日期，且全部可被使用者值覆蓋；撰寫 `Tests/GlucoseCoreTests/InsulinSettingsTests.swift`：「不確定」預設整數且上限 30、使用者值覆蓋內建值、ICR 留空可運作，`swift test` 通過
- [x] 2.4 實作 `Packages/GlucoseCore/Sources/GlucoseCore/DoseValidation.swift`：驗證劑量為正數、符合刻度、不超過上限，回傳可顯示的原因但不阻止修正後儲存；撰寫 `Tests/GlucoseCoreTests/DoseValidationTests.swift`：5.5 單位對整數筆型被提示、超過上限被提示、0 與負數被拒，`swift test` 通過

## 3. 劑量建議與防護（dose-suggestion）

- [x] 3.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/IOBCalculator.swift`：以 DIA 線性衰減估算仍作用的短效胰島素；撰寫 `Tests/GlucoseCoreTests/IOBCalculatorTests.swift`：剛打完為全量、DIA 一半為一半、超過 DIA 為 0、多筆累加，`swift test` 通過
- [x] 3.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/DoseSuggester.swift`：餐時 + 校正 − IOB、四捨五入到刻度、不為負、受單次上限截斷並標示；輸出數字、依據（起始估計、歷史相似餐、使用者 ICR/ISF）與信心；低血糖與下降趨勢時不輸出劑量；撰寫 `Tests/GlucoseCoreTests/DoseSuggesterTests.swift`：60 g 且 ICR 10 得 6 單位、62 mg/dL 無建議、34 截斷為 30 並標示、IOB 扣除、餐前血糖過舊時標示、使用者 ICR 優先於其他依據，`swift test` 通過
- [x] 3.3 在 `Packages/GlucoseCore/Sources/GlucoseCore/DoseSuggester.swift` 加入歷史相似餐（碳水 ±15%、餐前血糖 ±30 mg/dL、結果落在目標內、至少 5 筆、取實際施打量中位數）與起始估計（TDD 的 500/1800 規則，標示為估計值）；補充 `DoseSuggesterTests.swift`：4 筆不啟用、5 筆啟用且取中位數、結果不在目標內的餐不納入、TDD 40 得 ICR 12.5，`swift test` 通過
- [x] 3.4 實作 `Packages/GlucoseCore/Sources/GlucoseCore/LongActingSuggester.swift`：預設維持昨日劑量；連續 3 天空腹平均偏離目標且夜間無低點才建議微調，每次不超過調整上限；夜間低點不建議增加；資料不足維持並說明；撰寫 `Tests/GlucoseCoreTests/LongActingSuggesterTests.swift`：三種情境、調整量被上限限制、資料不足，`swift test` 通過

## 4. 紀錄品質與補記（record-quality、meal-record）

- [x] 4.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/RecordQuality.swift`：可用性判斷與不可用原因清單（缺碳水、缺餐前血糖、與前後餐間隔不足 3 小時、餐後有未記錄進食事件、使用者標記）、依餐別的可用筆數與解鎖進度；撰寫 `Tests/GlucoseCoreTests/RecordQualityTests.swift`：完整餐為可用、間隔 90 分鐘不可用、缺碳水不可用但保留、標記運動不可用、午餐 4/10 顯示還差 6，`swift test` 通過
- [x] 4.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/MealDetector.swift`：血糖 30 分鐘內上升達 40 mg/dL 且前後 2 小時無餐紀錄時產生「可能進食」事件；已略過的事件不再產生；撰寫 `Tests/GlucoseCoreTests/MealDetectorTests.swift`：平穩無事件、快速上升有事件、附近已有餐紀錄無事件、略過後不重複，`swift test` 通過

## 5. 本地儲存（meal-record 隱私）

- [ ] 5.1 實作 `GlucoseGuard/GlucoseGuard/Services/MealStore.swift`：餐紀錄、我的餐點、設定與已略過事件存為帶 `schemaVersion` 的 JSON（Application Support）；寫入採先寫暫存再取代；實作 `GlucoseGuard/GlucoseGuard/Services/PhotoStore.swift`：照片壓縮後存檔、依檔名讀取、刪除餐紀錄時一併刪除；驗證：在模擬器建立、重啟 App 後資料仍在，且儲存過程沒有任何網路請求
- [x] 5.2 在 `Packages/GlucoseCore` 補上儲存格式的純邏輯測試 `Tests/GlucoseCoreTests/MealStoreFormatTests.swift`：舊版本 `schemaVersion` 可讀、未知欄位被忽略、損毀檔案不使整體讀取失敗，`swift test` 通過

## 6. 設定畫面（insulin-settings）

- [ ] 6.1 實作 `GlucoseGuard/GlucoseGuard/Views/InsulinSettingsView.swift`：短效與長效的品牌、產品、筆型選擇（含「不確定」）、刻度、單次上限、DIA、分餐別 ICR/ISF/目標血糖（可留空）、輸入每日總劑量產生起始估計並顯示標示；驗證：在模擬器選擇各選項後設定值被正確帶入與覆蓋
- [ ] 6.2 實作每日長效記錄入口 `GlucoseGuard/GlucoseGuard/Views/LongActingLogView.swift`：輸入單位與時間、顯示當日建議與依據、可選早上提醒（本地通知）、漏記不顯示警告；驗證：模擬器中記錄後隔天顯示正確的維持或微調建議

## 7. 拍照記錄流程（meal-record）

- [ ] 7.1 實作 `GlucoseGuard/GlucoseGuard/Views/CameraPicker.swift`（`UIImagePickerController` 包裝）與 `GlucoseGuard/GlucoseGuard/Views/MealCaptureView.swift`：拍照後顯示餐卡片（照片、時間、碳水、建議單位、實際單位、餐前血糖與新鮮度），過舊時沿用探測版的更新或手動輸入；在 `Info.plist` 加入 `NSCameraUsageDescription`；驗證：實機拍照到儲存的步驟數與時間（目標約 20 秒內）
- [ ] 7.2 實作儀式感：儲存時輕微觸覺回饋與蓋章動畫（約 1 秒、可略過）於 `GlucoseGuard/GlucoseGuard/Views/MealCardView.swift`；驗證：實機觀察動畫可略過且不增加點擊步驟
- [ ] 7.3 實作「我的餐點」`GlucoseGuard/GlucoseGuard/Views/MyMealsView.swift`：存為我的餐點、選擇後帶入碳水、當次修改不影響已存餐點、可選擇更新；驗證：模擬器中套用 55 g 後改 40 g，該筆為 40 g 而餐點仍為 55 g
- [ ] 7.4 實作 App Intent `GlucoseGuard/GlucoseGuard/Intents/OpenCaptureIntent.swift`（`開啟拍餐`，開啟 App 並直接進入拍照畫面）；驗證：捷徑 App 中可執行並直接開啟相機

## 8. 列表、建議與補記畫面（dose-suggestion、record-quality、meal-record）

- [ ] 8.1 實作 `GlucoseGuard/GlucoseGuard/Model/MealModel.swift`：整合 `GlucoseHealthStore`、`MealStore`、`DoseSuggester` 與 `RecordQuality`，提供建立、編輯、刪除餐紀錄與當前建議；驗證：模擬器 DEBUG 示範資料下建議與防護行為與單元測試一致
- [ ] 8.2 實作 `GlucoseGuard/GlucoseGuard/Views/MealListView.swift` 與餐詳細畫面：以日分組、顯示餐後 4 小時血糖曲線（從 Health 讀取）、建議值與實際值、可用性與不可用原因、運動與生病標記；每個劑量畫面顯示與醫療團隊討論的提示；驗證：模擬器顯示各狀態，文字語氣中性
- [ ] 8.3 實作建議顯示元件 `GlucoseGuard/GlucoseGuard/Views/SuggestionView.swift`：數字、依據、信心、「已受上限限制」、「IOB 扣除」、低血糖時改顯示處理提示；驗證：模擬器分別以正常、62 mg/dL、34 單位超限、剛打過針四種情境檢查畫面
- [ ] 8.4 實作補記卡片 `GlucoseGuard/GlucoseGuard/Views/PossibleMealCardView.swift`：回到前景時執行偵測，在首頁顯示可略過的卡片，略過後不再出現；預設不發通知；驗證：以示範資料製造一次上升，確認出現卡片、略過後不再出現
- [ ] 8.5 實作進度畫面 `GlucoseGuard/GlucoseGuard/Views/DataProgressView.swift`：依餐別顯示可用筆數與還差幾筆，不顯示連續天數與完成率；驗證：模擬器中午餐 4/10 顯示「還差 6 筆」，漏記一天不改變數字
- [ ] 8.6 更新 `GlucoseGuard/GlucoseGuard/GlucoseGuardApp.swift` 的分頁：加入餐紀錄、設定入口，保留探測版的診斷與探測設定；驗證：模擬器可到達所有畫面

## 9. 文件與實機驗證

- [ ] 9.1 更新 `README.md`：說明餐記錄流程、胰島素設定、建立「開啟拍餐」捷徑與背面輕點、建議的依據與防護、安全提醒，並確認步驟可照做
- [ ] 9.2 由使用者在實機連續記錄至少 1 週，回報：每餐記錄所需時間、建議與實際施打差異、哪些防護被觸發、可用紀錄累積速度；結論寫入 `openspec/changes/add-meal-log/findings.md`

## Workflow follow-up

- 使用者確認筆型與長效劑型後，更新內建預設值並在 `design.md` 的 Open Questions 移除對應項目。
- 各門檻（低血糖、目標範圍、相似餐容許範圍、資料門檻）與醫療團隊討論後，調整預設值。
- 後續變更：階段 2 反推 ICR/ISF 報告、經期與氣溫情境資料、回憶相簿與彙整、鎖定畫面小工具與控制中心按鈕。
- 暫停中的 `add-glucose-cycle-tracker` 重新規劃時，與本變更的 `MealRecord` 對齊。
- 完成後執行 `openspec archive add-meal-log`。
