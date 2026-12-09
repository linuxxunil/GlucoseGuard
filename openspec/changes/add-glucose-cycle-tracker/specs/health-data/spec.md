# Spec Delta

## Purpose

讓 App 能在使用者授權後，從 Apple Health 讀取血糖、胰島素、碳水化合物與月經紀錄，並把在 App 內記錄的胰島素寫回 Apple Health，作為所有追蹤與分析的資料來源。

## ADDED Requirements

### Requirement: 請求 Apple Health 授權
系統 SHALL 在首次需要資料時向使用者請求以下 Apple Health 權限：讀取血糖、胰島素注射、碳水化合物、月經流量；寫入胰島素注射。系統 MUST 只請求上述類型。

#### Scenario: 首次開啟 App
- **WHEN** 使用者第一次開啟 App 且尚未回應過授權
- **THEN** 系統顯示 Apple Health 權限畫面，列出上述讀取與寫入類型

#### Scenario: 裝置不支援 Apple Health
- **WHEN** App 在不支援 Apple Health 的裝置（例如 iPad 舊機型）上執行
- **THEN** 系統顯示「此裝置不支援 Apple Health」的說明，且不嘗試讀取資料

### Requirement: 讀取血糖資料
系統 SHALL 讀取分析期間內（預設 90 天，可設 30／90／180／365 天）所有血糖樣本，不論來源 App 或裝置，並一律以 mg/dL 保存其數值與時間。

#### Scenario: 血糖儀同步了新讀數
- **WHEN** 血糖儀已把讀數寫入 Apple Health，且使用者開啟 App 或下拉重新整理
- **THEN** 新讀數出現在總覽與趨勢中

#### Scenario: 來源以 mmol/L 記錄
- **WHEN** Apple Health 中的樣本是以 mmol/L 記錄的 6.0
- **THEN** 系統保存為約 108 mg/dL

### Requirement: 讀取胰島素、碳水與月經資料
系統 SHALL 讀取分析期間內的胰島素注射（含劑量與基礎／速效分類）、碳水化合物攝取，以及月經流量紀錄（排除標記為「無」的紀錄，保留「週期開始」標記）。未分類的胰島素 MUST 保留為「未分類」並計入每日總量。

#### Scenario: 胰島素帶有給藥原因
- **WHEN** 一筆胰島素樣本的原因標記為 basal
- **THEN** 系統將它計入當日基礎胰島素

#### Scenario: 月經紀錄為「無」
- **WHEN** 一筆月經流量樣本的值為「無」
- **THEN** 系統不把那天當作出血日

### Requirement: 部分授權仍可運作
系統 SHALL 在使用者只授權部分類型時，以可取得的資料繼續運作，並在缺資料的區塊說明需要哪種資料。

#### Scenario: 沒有授權月經資料
- **WHEN** 使用者拒絕月經流量讀取權限
- **THEN** 血糖追蹤與氣溫分析仍正常顯示，週期相關區塊顯示「沒有月經紀錄」的提示

### Requirement: 記錄胰島素注射
系統 SHALL 讓使用者輸入胰島素劑量（0.5–100 單位，0.5 為單位）、類型（基礎或速效）與時間（不得晚於現在），並寫入 Apple Health；寫入成功後 MUST 重新載入資料。

#### Scenario: 成功記錄
- **WHEN** 使用者輸入 4 單位速效、時間為現在，並按下儲存
- **THEN** Apple Health 新增一筆 4 IU、原因為 bolus 的胰島素樣本，且今日胰島素總量增加 4

#### Scenario: 寫入權限被拒
- **WHEN** 使用者未授權寫入胰島素並嘗試儲存
- **THEN** 系統顯示錯誤訊息，說明需要在「健康」App 中開啟寫入權限，且不關閉輸入畫面
