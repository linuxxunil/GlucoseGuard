# Proposal

## Why

使用者希望依月經週期的不同階段調整胰島素建議。文獻顯示部分第一型糖尿病女性在排卵前後到黃體期胰島素敏感度下降、血糖偏高，但整體證據不一致、個人差異大（Brown 2015；Gamarra & Trimboli 2023 系統性回顧；Diabetes Care 2026 77 人觀察研究的平均差異約 2.6%）。因此不能套用文獻平均值，而要先用使用者自己多個週期的資料確認她是否有明顯的階段差異，再給出有上下限、可撤回、由使用者開啟的調整。

目前 `add-meal-context` 只能記錄月經開始日，且明確規定情境「只描述、不影響建議」。使用者在探索中決定推翻這個限制（三種劑量都要依階段調整，長效採提前調整），本變更記錄這個決定與相應的防護。

## What Changes

- 月經改為長期紀錄：每次月經有開始日與結束日（結束日可之後補），可編輯與刪除；舊的「手動開始日」自動轉換。
- 首次設定：典型週期天數、月經天數、最近一次月經；之後以「輸入值當作 2 個週期」與最近 6 個實際週期加權推估週期長度，並計算週期變動幅度判斷是否規律。
- 劑量用的五段分期：月經、濾泡、排卵、黃體早、黃體晚（排卵日＝推估週期長度 − 14）。
- 餐時與校正劑量的階段係數：以使用者各階段「結果良好的餐」每 10 g 用量相對濾泡期的比值估計，限制 0.9–1.2，需至少 3 個完整週期，由使用者開啟才套用；月經開始或超過推估日期即歸 1。
- 長效提前調整計畫（**BREAKING** 相對於 `add-meal-context` 的「情境不影響建議」）：近 3 個週期中至少 2 個黃體晚期空腹平均高於濾泡期 20 mg/dL 以上、週期規律時，建議在推估黃體晚期前 3 天加量（現有步長規則，最多 2 單位）、推估月經前 3 天減回；出現低血糖、月經提早或不規律時取消或改為只提醒。
- 比較畫面改用五段分期，並顯示個人階段差異的依據。

## Capabilities

### New Capabilities
- `cycle-tracking`: 月經長期紀錄（開始與結束）、首次設定、週期長度與規律性推估、五段劑量分期。
- `cycle-meal-factor`: 依個人資料估計各階段的餐時與校正係數，含門檻、上下限、啟用與歸 1 規則。
- `cycle-long-acting-plan`: 長效胰島素的週期提前加量與減回計畫，含觸發條件、取消條件與和每日長效規則的合併上限。

### Modified Capabilities

（主規格尚未歸檔；本變更取代 `add-meal-context` 中「比較只描述，不改變建議」與手動月經開始日的需求，關係寫在設計。）

## Impact

- `Packages/GlucoseCore`：新增 `PeriodRecord`、`CycleProfile`（首次設定與加權推估）、`DosingPhase`、`CycleMealFactorEstimator`、`CycleLongActingPlanner`；修改 `StoreSnapshot`（`periods`、`cycleProfile`、`cycleDosingSettings`，並遷移 `manualPeriodStarts`）、`CycleSources`、`DoseSuggester`（套用係數）、`LongActingSuggester`（合併上限）。
- App：`ContextSettingsView` 改為月經紀錄與首次設定；新增 `CycleDosingView`（依據、開關）；`SuggestionView`、`LongActingLogView` 顯示週期調整；本地通知於加量與減回當天提醒。
- 資料檔：新增欄位皆容許缺省；舊 `manualPeriodStarts` 轉為沒有結束日的月經紀錄。
- 無新權限、無網路請求。
