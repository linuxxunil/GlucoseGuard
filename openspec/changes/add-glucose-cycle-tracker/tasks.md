# Tasks

## 1. 專案骨架

- [ ] 1.1 建立 `project.yml`（XcodeGen：iOS 17 App 目標 GlucoseGuard（顯示名稱「守護血糖」）、本地套件 `Packages/GlucoseCore`、HealthKit entitlement `App/GlucoseGuard.entitlements`、Info.plist 的 `NSHealthShareUsageDescription`／`NSHealthUpdateUsageDescription`／`NSLocationWhenInUseUsageDescription`），並確認 `xcodegen generate` 產生可開啟的專案
- [ ] 1.2 建立 `Packages/GlucoseCore/Package.swift`（library ＋ test target，只依賴 Foundation），並確認 `swift build` 成功
- [ ] 1.3 新增 `.gitignore`（排除 `*.xcodeproj`、`.build/`、`DerivedData/`），確認 `git status` 不出現產生檔

## 2. 核心模型與週期階段（cycle-phases）

- [ ] 2.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/Models.swift`：讀數、胰島素、碳水、月經、氣溫、目標範圍、單位換算、週期階段、氣溫區間（含 22.0°C 邊界）、DailySummary；以 `swift build` 驗證
- [ ] 2.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/CycleAnalyzer.swift`：月經分群（>7 天間隔、cycle-start 標記）、平均週期（最近 6 個、18–60 天、預設 28）、每日階段與「預估」、未知階段規則
- [ ] 2.3 撰寫 `Packages/GlucoseCore/Tests/GlucoseCoreTests/CycleAnalyzerTests.swift`，涵蓋 cycle-phases 規格所有情境（連續出血、兩次月經、只有一次、漏記 90 天、28 天週期各階段邊界、目前週期為預估、紀錄之前、第 36 天未知），並確認 `swift test` 通過
- [ ] 2.4 撰寫 `Packages/GlucoseCore/Tests/GlucoseCoreTests/ModelsTests.swift`：單位換算（6.0 mmol/L ≈ 108 mg/dL、顯示格式）、氣溫區間邊界，確認 `swift test` 通過

## 3. 血糖彙總與情境分析（glucose-tracking、context-analysis）

- [ ] 3.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/GlucoseAnalyzer.swift` 的每日彙總：平均、SD、最低／最高、TIR／低／高比例、CV、胰島素分類總量（無紀錄為無資料）、碳水、週期與氣溫
- [ ] 3.2 撰寫 `Packages/GlucoseCore/Tests/GlucoseCoreTests/DailySummaryTests.swift`：四筆讀數情境（平均 127.5、TIR 50%）、單筆讀數無 SD、無胰島素日不計入平均，確認 `swift test` 通過
- [ ] 3.3 在 `GlucoseAnalyzer.swift` 實作分組統計（階段、區間、組合）、每 10 g 碳水速效量、GMI、氣溫相關性（<5 天不計算）
- [ ] 3.4 在 `GlucoseAnalyzer.swift` 實作解讀規則（低血糖優先、需求較高、已自行調整、相近、<5 天資料不足）與類似情境參考（組合→僅階段→僅區間、≥4 天、前三分之一至少 2 天）
- [ ] 3.5 撰寫 `Packages/GlucoseCore/Tests/GlucoseCoreTests/AnalysisTests.swift`：涵蓋 context-analysis 規格的分組、空組合、三種解讀情境與優先順序、相關性斜率、類似情境的退回比對與資料不足，確認 `swift test` 通過
- [ ] 3.6 新增 `Packages/GlucoseCore/Sources/GlucoseCore/SampleData.swift`：可重現（固定亂數種子）的 120 天示範資料（含黃體期偏高、炎熱日偏低的模式），並以測試確認示範資料讓「黃體期」被解讀為需求較高

## 4. Apple Health 整合（health-data）

- [ ] 4.1 實作 `App/Services/HealthKitService.swift`：可用性檢查、授權（僅規格列出的類型）、並行讀取血糖（mg/dL）、胰島素（basal/bolus/未分類）、碳水、月經（排除「無」、保留 cycle-start）
- [ ] 4.2 在 `HealthKitService.swift` 實作胰島素寫入（IU ＋ 給藥原因 metadata），錯誤轉為使用者可讀訊息
- [ ] 4.3 實作 `App/Views/InsulinLogView.swift`：劑量 0.5–100（0.5 步進）、類型、時間不晚於現在；寫入失敗時保留畫面並顯示錯誤；在實機確認新紀錄出現在「健康」App

## 5. 氣溫（weather-context）

- [ ] 5.1 實作 `App/Services/WeatherService.swift`：Open-Meteo archive ＋ forecast（past_days=7）合併、平均缺值時以最高最低平均、經緯度四捨五入兩位、只補抓缺少的日期
- [ ] 5.2 實作氣溫 JSON 快取（Application Support，以位置為 key）與離線退回；以關閉網路的模擬器確認分析仍顯示並出現「氣溫資料可能不是最新」
- [ ] 5.3 實作 `App/Services/LocationService.swift`（一次性定位、拒絕時保留原位置）與設定頁的手動經緯度輸入，預設台北

## 6. App 狀態與畫面

- [ ] 6.1 實作 `App/Model/AppModel.swift`（@Observable、@MainActor）：載入流程、設定（分析期間、單位、目標、位置）、錯誤狀態、回到前景與下拉重新整理；DEBUG 下可切換示範資料
- [ ] 6.2 實作 `App/GlucoseGuardApp.swift` 與 `App/Views/RootView.swift`（分頁：總覽、趨勢、分析、設定；不支援 Health 時的說明畫面）
- [ ] 6.3 實作 `App/Views/DashboardView.swift`：最新讀數與狀態顏色、24 小時曲線含目標區帶、今日胰島素、週期日與階段（預估標示）、今日氣溫、類似情境參考卡（描述語氣＋醫療提示）、無資料指引
- [ ] 6.4 實作 `App/Views/TrendsView.swift`：7/14/30/90 天切換、每日平均血糖（背景依階段著色）、胰島素堆疊長條、氣溫線、期間統計（平均、TIR、低血糖、CV、GMI）
- [ ] 6.5 實作 `App/Views/AnalysisView.swift`：頂端醫療提示、依階段與氣溫的統計表與解讀、組合列表、相關性說明、估算方式說明
- [ ] 6.6 實作 `App/Views/SettingsView.swift`：單位、目標範圍、分析期間、位置、重新授權說明、關於與免責
- [ ] 6.7 新增 `App/Views/Components.swift`（共用卡片、顏色、醫療提示元件）

## 7. 文件與整合驗證

- [ ] 7.1 撰寫 `README.md`（繁中）：功能、安裝步驟（xcodegen、Team 設定、實機）、資料與隱私、分析方法與限制、`swift test` 指令，並確認指令可照做
- [ ] 7.2 在 Mac 上以 Xcode 建置 App、在模擬器以示範資料走過四個分頁，並在實機確認讀到血糖儀寫入 Health 的資料（需使用者在自己的 Mac／iPhone 上進行）

## Workflow follow-up

- 使用者審閱並實機驗證後，執行 `openspec archive add-glucose-cycle-tracker` 將規格併入 `openspec/specs/`。
