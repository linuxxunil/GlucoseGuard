# Design

## Context

- 血糖來源是安耐糖（魚躍）CGM，每 3 分鐘一筆，透過安耐糖 App 寫入 Apple Health。App Store 頁面確認有接入 HealthKit，但官方沒有說明寫入延遲；部分 CGM 品牌（如 Dexcom、Eversense）寫入 Health 會延遲約 3 小時。
- 本變更是探測版，目的見 proposal.md。後續的「餐」紀錄、拍照估碳水、以自己歷史為參考的劑量資訊（方式 B）、經期與氣溫分析，都依賴這裡的結論。
- 先前草擬的 `Packages/GlucoseCore/Sources/GlucoseCore/Models.swift` 已有 `GlucoseReading` 與 `GlucoseUnit`，可沿用。

## Goals / Non-Goals

**Goals:**
- 在使用者的 iPhone 上，用真實資料回答：讀得到嗎？完整嗎？延遲多久？打開安耐糖會觸發同步嗎？
- 把可重用的純邏輯（間隔、缺口、延遲統計、新鮮度判斷）放進 `GlucoseCore`，讓後續變更直接延伸。

**Non-Goals:**
- 胰島素、碳水、餐紀錄、拍照、經期、氣溫、劑量資訊，都留給後續變更。
- 不寫入 Apple Health。
- **藍牙直接讀取安耐糖感測器：本階段不做，使用者明確表示之後要嘗試。** 屆時需先研究：感測器通訊協定與加密、是否會與官方 App 搶藍牙連線而造成資料中斷、感測器暖機與失效時的備援、法規與使用條款。

## Decisions

### 1. 讀取方式：HKAnchoredObjectQuery ＋ HKObserverQuery ＋ 背景通知
- 首次載入用 anchored query 取得 30 天資料並保存 anchor；之後每次只取 anchor 之後新增的樣本。
- observer query 搭配 `enableBackgroundDelivery(for: bloodGlucose, frequency: .immediate)`，有新資料時喚醒 App（實際頻率由 iOS 決定）。
- 免費 Apple ID（Personal Team）簽名時，Background Delivery 權限可能無法取得描述檔，因此專案預設**不含**此權限；App 開著時 observer query 仍可即時更新。付費開發者帳號才加回 `com.apple.developer.healthkit.background-delivery`，並呼叫 `enableBackgroundDelivery`。
- 替代方案：每次重新查詢 30 天全部資料 → 簡單，但無法分辨哪些是「新出現」的樣本，也就無法量測延遲。

### 2. 延遲量測：以「首次讀到時間」近似寫入時間
- HealthKit 不提供樣本寫入 Health 的時間。改為記錄 App 第一次透過 anchor 拿到該樣本的時間，觀測延遲 = 首次讀到 − 量測結束時間。
- 這是上限值：若 App 沒被即時喚醒，觀測延遲會比真實延遲長。因此同時記錄「取得方式」（前景、背景通知、回到前景），統計時可只看背景通知與前景的樣本。
- 首次載入時已存在的樣本不計入（spec 已規定）。
- 延遲紀錄以 JSON 存在 Application Support，只保留 14 天。

### 3. 純邏輯放在 GlucoseCore
- `ReadingDiagnostics`：依來源計算每日筆數、間隔中位數、>15 分鐘缺口、最長缺口。
- `LatencyStats`：中位數、P90、樣本數。
- `CurrentGlucoseResolver`：輸入 Health 最新讀數、手動輸入、現在時間，輸出要顯示的目前血糖、新鮮度與是否該詢問。
- 都只依賴 Foundation，以 `swift test` 測試。

### 4. 打開安耐糖：URL Scheme 優先，捷徑為保底
- iOS 無法列出其他 App 的 URL Scheme，必須事先知道並寫進 `LSApplicationQueriesSchemes` 才能用 `canOpenURL` 檢查。設定頁提供「自訂 URL Scheme」欄位與測試按鈕，讓使用者把查到的代號填進去實測。
- 捷徑：`shortcuts://run-shortcut?name=<名稱>`，使用者先在「捷徑」App 建立只含「打開 App：安耐糖」的捷徑。保證可行，但會短暫閃過捷徑 App。
- 切回偵測：監聽 scenePhase 回到 `.active`，若有「等待安耐糖更新」的旗標就重讀，並比較最新讀數時間。

### 5. 手動輸入只存在 App 內
- 以 UserDefaults 保存最近一筆手動輸入（數值、趨勢、時間）。不寫入 Health，避免和 CGM 曲線混在一起，影響之後的餐後分析。

### 6. 專案結構：只用 Xcode，不用 XcodeGen
- 使用者在 Xcode 27 建立專案並納入版控；App 程式碼放在 `GlucoseGuard/GlucoseGuard/`，利用 Xcode 的同步資料夾，雲端新增的 `.swift` 檔不需修改專案檔。
- 專案設定（能力、Info 鍵值、套件連結）由使用者依步驟在 Xcode 操作，避免手動編輯 `project.pbxproj`。
- 替代方案：XcodeGen 以 `project.yml` 產生專案 → 設定可由雲端修改，但需要安裝第三方工具；對單人、設定很少變動的專案效益不大。

### 7. 畫面
- 單一主畫面：目前血糖卡（數值、趨勢、時間、來源、新鮮度）、30 天每日筆數與缺口清單、延遲統計、24 小時曲線（Swift Charts）。
- 設定頁：打開安耐糖的方式與測試、新鮮度門檻（預設 15 分鐘）、匯出診斷摘要（純文字，可貼給開發者，不含原始讀數）。

## Risks / Trade-offs

- [背景通知頻率受 iOS 限制，延遲量測偏高] → 分別統計取得方式；必要時請使用者讓 App 停在前景 30 分鐘做一次「前景量測」。
- [安耐糖沒有公開 URL Scheme] → 捷徑保底；兩者都不可用時仍可手動輸入。
- [使用者未授權讀取時 iOS 不會告知，看起來像「沒有資料」] → 無資料畫面同時列出授權與同步兩種可能原因與檢查步驟。
- [首次載入 30 天約 14,400 筆] → anchored query 一次取完、背景執行，計算在 GlucoseCore 中為線性時間。

## Migration Plan

新功能，無遷移。安裝：`git pull` → 用 Xcode 開啟 `GlucoseGuard/GlucoseGuard.xcodeproj` → 設定 Team → 安裝到配戴安耐糖的 iPhone。探測完成後，把延遲與完整性結論寫回後續變更的 design.md。

## Open Questions

- 安耐糖的 URL Scheme 是什麼（可能沒有）。不影響規格：設定頁可自訂，並有捷徑保底。
