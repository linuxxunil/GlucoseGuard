## 1. CGM 指標與每日分布（核心）

- [x] 1.1 新增 `Packages/GlucoseCore/Sources/GlucoseCore/CGMMetrics.swift`：資料完整度、平均、GMI、變異係數、範圍內與 <70、<54、>180、>250 比例；並新增 `Tests/GlucoseCoreTests/CGMMetricsTests.swift`（規格的 70/5/1/25 情境、完整度 60% 標示不足、空資料）；驗證：`swift test` 通過
- [x] 1.2 新增 `Packages/GlucoseCore/Sources/GlucoseCore/DailyProfile.swift`：每小時 5／25／50／75／95 百分位，少於 10 筆回傳 nil；並新增 `Tests/GlucoseCoreTests/DailyProfileTests.swift`（線性內插、跨時區以傳入 calendar 計、少於 10 筆留空）；驗證：`swift test` 通過

## 2. 報告資料彙整（核心）

- [x] 2.1 新增 `Packages/GlucoseCore/Sources/GlucoseCore/DoctorReport.swift`：`DoctorReport` 各區塊資料型別與 `DoctorReportBuilder`，完成期間計算、設定摘要（含比例來源與採用日期、未設定）、CGM 區塊與餐前胰島素摘要（照建議／高於／低於、差異中位數、餐後目標內比例、餐後低血糖次數、少於 3 餐資料不足）；並新增 `Tests/GlucoseCoreTests/DoctorReportTests.swift` 涵蓋規格情境；驗證：`swift test` 通過
- [x] 2.2 在 `DoctorReport.swift` 加入比例估計對照、長效每日列表與統計（含週期計畫加量／回到基準日期與取消原因）、週期區塊（五段分期、係數、計畫狀態與每週期空腹差、開關狀態，無月經資料時省略）、門檻清單（讀取實際參數常數）；在 `DoctorReportTests.swift` 補測試；驗證：`swift test` 通過

## 3. App：產生與分享

- [ ] 3.1 修改 `GlucoseGuard/GlucoseGuard/Model/MealModel.swift`：`doctorReport(days:)` 以期間起點重新載入讀數，在背景呼叫 `DoctorReportBuilder`；驗證：實機 90 天產生時畫面不卡住並顯示進度
- [ ] 3.2 新增 `GlucoseGuard/GlucoseGuard/Views/Report/ReportPages.swift`：封面＋設定、CGM 指標＋分布圖（Swift Charts）、餐前、比例、長效（每頁最多 31 列）、週期、門檻清單等 A4 頁面，每頁頁尾醫療提示與頁碼；驗證：實機預覽各頁排版不超出頁面
- [ ] 3.3 新增 `GlucoseGuard/GlucoseGuard/Services/ReportPDFRenderer.swift`：以 `ImageRenderer` 逐頁輸出向量 PDF 到暫存檔；驗證：實機產生的 PDF 文字可選取、可在「檔案」開啟與列印
- [ ] 3.4 新增 `GlucoseGuard/GlucoseGuard/Views/Report/DoctorReportView.swift` 並從 `Views/SettingsHomeView.swift` 進入：期間選擇（14／30／90，預設 30）、可選名稱（不儲存）、產生、PDFKit 預覽、`ShareLink` 分享；驗證：實機以 AirDrop 或「儲存到檔案」送出，未輸入名稱時封面無姓名

## 4. 文件與實機驗證

- [x] 4.1 更新 `README.md`：如何產生報告、內容各區塊、指標定義、隱私（本機產生、不上傳、不含照片與位置）；確認步驟可照做
- [ ] 4.2 由使用者實機產生 30 天報告並交給醫療團隊，回報：醫師是否看得懂、缺少哪些資訊、門檻清單的回覆；結論寫入 `openspec/changes/add-doctor-report/findings.md`

## Workflow follow-up

- 醫師回覆的門檻若與預設不同，另開變更調整參數。
- 完成後執行 `openspec archive add-doctor-report`。
