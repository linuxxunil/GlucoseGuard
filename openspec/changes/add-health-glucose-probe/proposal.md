# Proposal

## Why

後續所有功能（以「餐」為單位的紀錄、餐後曲線分析、經期與氣溫比較、參考自己歷史的劑量資訊）都建立在「安耐糖 CGM 的血糖能穩定從 Apple Health 取得」這個前提上，但目前還不知道 App 實際讀到的資料是否完整，也不知道安耐糖寫入 Health 的延遲有多久。已知部分 CGM 品牌寫入 Health 會刻意延遲約 3 小時；若安耐糖也如此，餐前那一刻就不能只靠 Health 的資料。先做一個最小的探測版，在使用者的 iPhone 上實際驗證，再決定後續設計。

## What Changes

- 新增最小 iOS App：請求讀取 Apple Health 血糖的權限，讀取最近 30 天的血糖並顯示。
- 顯示資料診斷：每日筆數、平均讀數間隔、資料來源名稱、單位換算結果、最新一筆的時間與「距今幾分鐘」。
- 量測同步延遲：App 在前景時與 Health 有新資料時記錄「讀數時間 vs. 出現在 Health 的時間」，累積成延遲統計。
- 「目前血糖」新鮮度檢查：最新一筆超過 15 分鐘時，詢問使用者要「打開安耐糖更新」或「手動輸入目前血糖」；從安耐糖切回後自動重讀 Health。
- 手動輸入目前血糖與趨勢箭頭，只存在 App 內並標示為手動，不寫回 Health。
- 驗證「打開安耐糖」的兩種方式（URL Scheme、捷徑），並在 App 內顯示哪一種可用。
- 原本的提案 `add-glucose-cycle-tracker` 暫停，待探測結果出來後改以「餐」為單位重新規劃。

## Capabilities

### New Capabilities
- `glucose-source`: 從 Apple Health 取得 CGM 血糖讀數，並提供資料完整性與同步延遲的診斷。
- `current-glucose`: 判斷「目前血糖」是否夠新，在資料過舊時引導使用者打開安耐糖或手動輸入，提供可信的當下數值。

### Modified Capabilities
（無，目前沒有已封存的規格）

## Impact

- 新增程式碼：Xcode 專案 `GlucoseGuard/GlucoseGuard.xcodeproj` 與 App 程式碼 `GlucoseGuard/GlucoseGuard/`（SwiftUI）、`Packages/GlucoseCore/` 中與讀數診斷、新鮮度判斷相關的純邏輯與單元測試。先前草擬的 `Models.swift` 可重用其中的血糖讀數與單位換算。
- 權限：HealthKit 只讀血糖；Info.plist 需 `LSApplicationQueriesSchemes`（若找到安耐糖的 URL Scheme）。
- 不使用網路、不涉及胰島素、碳水、月經、氣溫，這些留給後續變更。
- 需要使用者有 Mac 與 Xcode，並安裝到配戴安耐糖的 iPhone 上實測。
- 與暫停中的 `add-glucose-cycle-tracker` 有重疊（`health-data`、`glucose-tracking`），該提案重新規劃時要改為延伸本變更的 `glucose-source` 與 `current-glucose`。
