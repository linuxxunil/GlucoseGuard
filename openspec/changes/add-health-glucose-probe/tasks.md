# Tasks

## 1. 專案骨架

- [x] 1.1 由使用者在 Xcode 建立 iOS App 專案 `GlucoseGuard/GlucoseGuard.xcodeproj`（SwiftUI、iOS 17 以上、顯示名稱「守護血糖」、Personal Team），開啟 HealthKit 能力（免費帳號不含 Background Delivery），在 Info 加入 `NSHealthShareUsageDescription` 與 `LSApplicationQueriesSchemes`（含 `shortcuts`），推送到 GitHub；確認 `xcodebuild -scheme GlucoseGuard -destination 'generic/platform=iOS Simulator' build` 成功。探測版即為正式 App 的第一版
- [x] 1.2 確認 `Packages/GlucoseCore/Package.swift` 可用 `swift build` 建置；將先前草擬但本變更用不到的 `CycleAnalyzer.swift`、`GlucoseAnalyzer.swift` 移出建置範圍（移到 `Packages/GlucoseCore/Drafts/`），確認 `swift build` 成功
- [x] 1.3 由使用者在 Xcode 把本地套件 `Packages/GlucoseCore` 加入 GlucoseGuard 目標（File → Add Package Dependencies → Add Local），確認 App 中 `import GlucoseCore` 可編譯
- [x] 1.4 確認 `.gitignore` 排除 `xcuserdata/`、`.build/`、`DerivedData/` 但保留 `.xcodeproj`，且 `git status` 不出現個人設定檔

## 2. 讀數診斷（glucose-source）

- [x] 2.1 精簡 `Packages/GlucoseCore/Sources/GlucoseCore/Models.swift`：`GlucoseReading` 加入來源名稱，保留 `GlucoseUnit` 換算，並撰寫 `Tests/GlucoseCoreTests/ModelsTests.swift`（6.0 mmol/L ≈ 108 mg/dL），確認 `swift test` 通過
- [x] 2.2 實作 `Packages/GlucoseCore/Sources/GlucoseCore/ReadingDiagnostics.swift`：依來源計算總筆數、每日筆數、間隔中位數、>15 分鐘缺口數與最長缺口、最新一筆距今分鐘數
- [x] 2.3 撰寫 `Tests/GlucoseCoreTests/ReadingDiagnosticsTests.swift`：每 3 分鐘一筆一整天（480 筆、中位數 3、缺口 0）、中間 2 小時中斷（缺口 1、最長 120）、多來源分開計算，確認 `swift test` 通過
- [x] 2.4 實作 `Packages/GlucoseCore/Sources/GlucoseCore/LatencyStats.swift`：觀測延遲紀錄（讀數時間、首次讀到時間、取得方式）、最近 7 天中位數與 P90、排除首次載入
- [x] 2.5 撰寫 `Tests/GlucoseCoreTests/LatencyStatsTests.swift`：1 分鐘延遲情境、首次載入顯示尚無樣本、7 天外資料排除、依取得方式篩選，確認 `swift test` 通過

## 3. 目前血糖判斷（current-glucose）

- [x] 3.1 實作 `Packages/GlucoseCore/Sources/GlucoseCore/CurrentGlucoseResolver.swift`：比較 Health 最新讀數與手動輸入取較新者、新鮮度（門檻預設 15 分鐘）、是否應詢問（同一筆最新資料選「稍後」後不再問）、手動輸入範圍 40–400 mg/dL 驗證與趨勢列舉
- [x] 3.2 撰寫 `Tests/GlucoseCoreTests/CurrentGlucoseResolverTests.swift`：6 分鐘前為新且不詢問、47 分鐘前為過舊且詢問、稍後後不再詢問、新讀數出現後重新可詢問、手動 20 mg/dL 被拒、Health 出現較新讀數時取代手動值，確認 `swift test` 通過

## 4. Apple Health 讀取（glucose-source）

- [x] 4.1 實作 `GlucoseGuard/GlucoseGuard/Services/GlucoseHealthStore.swift`：可用性檢查、只請求血糖讀取、anchored query 首次載入 30 天（mg/dL、保留來源名稱）、保存 anchor
- [x] 4.2 在 `GlucoseHealthStore.swift` 加入 observer query；若 entitlement 含 Background Delivery 才呼叫 `enableBackgroundDelivery(.immediate)`，新樣本依取得方式（前景、背景通知、回到前景）寫入延遲紀錄 `GlucoseGuard/GlucoseGuard/Services/LatencyLog.swift`（JSON 於 Application Support，保留 14 天）；在實機確認 App 開著時新讀數會自動出現

## 5. 打開安耐糖與手動輸入（current-glucose）

- [x] 5.1 實作 `GlucoseGuard/GlucoseGuard/Services/CGMAppLauncher.swift`：自訂 URL Scheme（`canOpenURL` 檢查）與捷徑 `shortcuts://run-shortcut?name=` 兩種方式、可用性狀態、測試動作（已驗證捷徑；URL Scheme 因不知道安耐糖的代號而略過，保留為選填功能）
- [x] 5.2 實作切回偵測：在 `GlucoseGuard/GlucoseGuard/Model/ProbeModel.swift` 監聽 scenePhase，「等待安耐糖更新」時回到前景自動重讀；仍過舊時顯示「安耐糖沒有立即同步到健康」並記錄一次未觸發更新；在實機分別測試兩種打開方式
- [x] 5.3 實作 `GlucoseGuard/GlucoseGuard/Views/ManualGlucoseView.swift`：數值（依單位）與五種趨勢、範圍驗證與低血糖提示、只存在 UserDefaults 不寫入 Health

## 6. 畫面

- [x] 6.1 實作 `GlucoseGuard/GlucoseGuard/GlucoseGuardApp.swift` 與 `GlucoseGuard/GlucoseGuard/Views/ProbeView.swift`：目前血糖卡（數值、趨勢、時間、來源、新鮮度）、過舊時的詢問（打開安耐糖／手動輸入／稍後）、24 小時曲線、無資料時的原因與檢查步驟、不支援 Health 時的說明；在模擬器以 DEBUG 示範資料確認版面
- [x] 6.2 實作 `GlucoseGuard/GlucoseGuard/Views/DiagnosticsView.swift`：依來源的 30 天每日筆數與缺口清單、延遲統計（中位數、P90、樣本數、取得方式）、「打開安耐糖未觸發更新」次數
- [x] 6.3 實作 `GlucoseGuard/GlucoseGuard/Views/ProbeSettingsView.swift`：URL Scheme 欄位與測試、捷徑名稱與測試、新鮮度門檻、單位、匯出診斷摘要（純文字、不含原始讀數）

## 7. 文件與實機驗證

- [x] 7.1 撰寫 `README.md`（繁中）：安裝步驟（Xcode 開啟專案、Team、實機、開發者模式）、建立「打開安耐糖」捷徑的步驟、探測要觀察的項目、`swift test` 指令，並確認步驟可照做
- [ ] 7.2 由使用者在配戴安耐糖的 iPhone 上執行至少 3 天，匯出診斷摘要，並把結論（完整性、延遲中位數與 P90、打開安耐糖是否觸發同步、可用的打開方式）寫入 `openspec/changes/add-health-glucose-probe/findings.md`

## Workflow follow-up

- 依 findings.md 的結論，重新規劃暫停中的 `add-glucose-cycle-tracker`（改以「餐」為單位，延伸 `glucose-source` 與 `current-glucose`）。
- 使用者驗證完成後，執行 `openspec archive add-health-glucose-probe`。
