# Proposal

> **⏸ 暫停（2026-12-09）**：探索討論後決定改以「餐」為單位紀錄與分析，並先以 `add-health-glucose-probe` 驗證安耐糖 CGM 的 Health 資料與同步延遲。待探測結論出來後，本提案將重新規劃，並延伸 `glucose-source` 與 `current-glucose` 規格。請勿直接 apply。

## Why

使用者的血糖儀會定期把讀數同步到 Apple Health，但 Health App 只能看單純的曲線，無法回答「月經週期的哪個階段、什麼樣的氣溫下，我的血糖會變差、胰島素需求會改變」。女性第一型／胰島素治療的糖尿病患者常見黃體期胰島素阻抗上升、天氣炎熱時吸收變快而容易低血糖；若能把自己的歷史資料依週期與氣溫整理，就能帶著具體數據和醫療團隊討論劑量調整。

## What Changes

- 新增 iOS App「守護血糖」（GlucoseGuard）（SwiftUI，iOS 17+），透過 HealthKit 讀取血糖、胰島素、碳水化合物與月經紀錄。
- 可在 App 內記錄胰島素注射（基礎／速效），並寫回 Apple Health，補足血糖儀沒有提供的胰島素資料。
- 依使用者位置（或手動輸入的座標）從 Open-Meteo 取得每日平均氣溫，並快取於裝置。
- 由月經紀錄重建週期，將每天標記為月經期／濾泡期／排卵期／黃體期（估算）。
- 血糖追蹤：最新讀數、24 小時曲線、每日平均、TIR（目標範圍內時間）、低／高血糖比例、CV、GMI，支援 mg/dL 與 mmol/L。
- 情境分析：依週期階段、氣溫區間及兩者組合，比較平均血糖、TIR、低血糖比例、每日胰島素總量與每 10 g 碳水的速效用量；計算氣溫與血糖／胰島素的相關性；產生文字解讀。
- 「類似情境參考」：依今天的週期階段與氣溫，找出歷史上相似的日子，顯示其中控制最好的那幾天實際用了多少胰島素。
- 安全規範：App 僅呈現描述性的歷史資料，不輸出處方式劑量建議，所有劑量相關畫面附上醫療免責提示。

## Capabilities

### New Capabilities
- `health-data`: 與 Apple Health 的授權、讀取（血糖、胰島素、碳水、月經）以及胰島素紀錄寫入。
- `weather-context`: 位置設定與每日氣溫的取得、合併與快取。
- `cycle-phases`: 由月經紀錄辨識每次月經、估算週期長度，並為任一天推算週期階段。
- `glucose-tracking`: 血糖讀數的每日彙總、目標範圍與單位設定，以及總覽與趨勢畫面。
- `context-analysis`: 依週期階段與氣溫分組的統計、相關性、解讀文字、類似情境參考，以及劑量相關的安全呈現規則。

### Modified Capabilities
（無，這是專案的第一個變更）

## Impact

- 新增程式碼：`project.yml`（XcodeGen）、`App/`（SwiftUI App 目標）、`Packages/GlucoseCore/`（純 Foundation 的分析套件與單元測試）。
- 依賴：HealthKit、CoreLocation、Swift Charts（系統框架）；Open-Meteo HTTP API（免金鑰，需網路）。
- 權限：HealthKit 讀寫、位置（使用期間）；需 HealthKit entitlement 與 Info.plist 用途說明。
- 隱私：健康資料只留在裝置上；對外只傳送經緯度（四捨五入至小數兩位）給 Open-Meteo 以查詢氣溫。
- 安裝需求：需在 Mac 上以 Xcode 建置並安裝到實機（HealthKit 在模擬器上無真實血糖資料）。
