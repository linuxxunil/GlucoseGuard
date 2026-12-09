# Spec Delta

## Purpose

從 Apple Health 取得安耐糖等 CGM 寫入的血糖讀數，並提供資料完整性與同步延遲的診斷，確認這個資料來源足以支撐後續以「餐」為單位的分析。

## ADDED Requirements

### Requirement: 請求血糖讀取權限
系統 SHALL 只請求讀取 Apple Health 血糖的權限，不請求寫入或其他資料類型。裝置不支援 Apple Health 時，MUST 顯示說明且不嘗試讀取。

#### Scenario: 首次開啟
- **WHEN** 使用者第一次開啟 App
- **THEN** 系統顯示 Apple Health 權限畫面，只列出「血糖」讀取

#### Scenario: 沒有讀到任何資料
- **WHEN** 授權後最近 30 天沒有任何血糖樣本
- **THEN** 系統說明可能原因：未授權（iOS 不會告知 App 讀取權限是否被拒）、安耐糖未開啟同步到「健康」，並提供前往「健康」App 的指引

### Requirement: 讀取最近 30 天的血糖
系統 SHALL 讀取最近 30 天所有來源的血糖樣本，數值一律換算並保存為 mg/dL，並保留每筆的量測時間與來源名稱。

#### Scenario: 來源以 mmol/L 記錄
- **WHEN** 樣本以 mmol/L 記錄為 6.0
- **THEN** 系統保存為約 108 mg/dL

#### Scenario: 多個來源
- **WHEN** Health 中同時有安耐糖與其他 App 寫入的血糖
- **THEN** 系統保留全部讀數，並可依來源分別檢視

### Requirement: 資料完整性診斷
系統 SHALL 依來源顯示：總筆數、每日筆數、讀數間隔的中位數、超過 15 分鐘的資料缺口數與最長缺口、最新一筆的量測時間與距今分鐘數。

#### Scenario: 每 3 分鐘一筆的 CGM
- **WHEN** 某來源一天內每 3 分鐘有一筆讀數且無中斷
- **THEN** 該日顯示 480 筆、間隔中位數 3 分鐘、缺口 0

#### Scenario: 感測器更換造成中斷
- **WHEN** 某天有一段 2 小時沒有讀數
- **THEN** 該日缺口數為 1，最長缺口顯示 120 分鐘

### Requirement: 量測同步延遲
系統 SHALL 在每筆讀數第一次被 App 讀到時，記錄「首次讀到時間 − 量測時間」作為該筆的觀測延遲，並顯示最近 7 天觀測延遲的中位數、第 90 百分位數與樣本數。只有 App 啟動後新寫入 Health 的讀數 MUST 計入延遲統計，首次載入時已存在的歷史讀數 MUST NOT 計入。

#### Scenario: 即時寫入的來源
- **WHEN** 安耐糖在量測後 1 分鐘寫入 Health，且 App 立即收到通知
- **THEN** 該筆觀測延遲約 1 分鐘

#### Scenario: 首次安裝
- **WHEN** App 第一次載入 30 天歷史資料
- **THEN** 延遲統計顯示「尚無樣本」，不把歷史讀數算成數天的延遲

### Requirement: 新資料通知
系統 SHALL 在 Apple Health 有新的血糖資料時更新畫面，包含 App 在背景時被系統喚醒的情況（以系統允許的頻率為限）。App 回到前景時 MUST 重新讀取。

#### Scenario: App 在前景時有新讀數
- **WHEN** App 開著且安耐糖寫入一筆新讀數
- **THEN** 畫面上的最新血糖與距今分鐘數自動更新
