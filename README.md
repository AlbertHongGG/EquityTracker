# EquityTracker

以 Flutter 開發的本機優先（Offline-first）記帳與資產追蹤應用程式，資料預設儲存於本機 SQLite，支援 Android 與 iOS。

## 核心功能

- **收支與資產管理**：日常收支紀錄、自訂分類、週期性帳目、收支趨勢與分類統計圖表，以及本機資料匯出與還原。
- **AI 語音與文字記帳**：支援語音與自然語言輸入記帳、批次分類整理；可自由切換 Google AI Studio、GeminiFlow、Vertex AI 或本地 Ollama。
- **通知自動記帳（Android）**：透過系統通知監聽服務（`NotificationListenerService`）於背景解析銀行與行動支付推播並自動入帳，點擊完成通知可直接進入編輯畫面。
- **跨 App 批次收據匯入（Android）**：透過受同簽章權限保護的 `ContentProvider`（Protocol v3）接收同簽章外部 App 無頭批次匯入收據，提供來源隔離的 ACID 冪等去重。
- **Notion 雲端同步**：將本機帳目同步至指定的 Notion Database。
- **App 內建更新（Android）**：檢查 GitHub Releases 新版本，於 App 內直接下載並觸發 APK 安裝。

## 權限與服務設定

| 功能 | 所需權限或設定 | 設定位置 |
| :--- | :--- | :--- |
| 通知自動記帳（Android） | 通知存取權（Notification Access） | Android 系統「設定 -> 應用程式 -> 特殊應用程式存取權 -> 通知存取權」 |
| 記帳完成推播通知 | 系統通知權限 | 首次使用或系統應用程式通知設定 |
| AI 語音記帳 | 麥克風錄音權限 | 首次使用或系統應用程式權限設定 |
| AI 智能記帳 | API Key 或本地端點位址 | App 內「設定 -> AI 設定」 |
| Notion 雲端同步 | Integration Token 與 Database ID | App 內「設定 -> Notion 設定」 |

## Notion 資料庫欄位規格

使用者須先於 Notion 建立對應 Database 並授予 Integration 存取權限（App 不會自動建表；連線驗證時會自動檢查以下欄位與型別是否齊全）：

| 欄位名稱 | 屬性型別 | 說明 |
| :--- | :--- | :--- |
| `名稱` | `Title` | 交易標題 |
| `交易類型` | `Select` | `expense`、`income`、`exchange` |
| `幣別` | `Select` | ISO 4217 代碼（如 `TWD`、`JPY`、`USD`） |
| `金額` | `Number` | 交易金額（換匯為換出金額） |
| `類別` | `Select` | 收支分類名稱（換匯自動填入 `換匯`） |
| `時間` | `Date` | 交易日期與時間 |
| `換入幣別` | `Select` | 換匯專用：換入幣別 |
| `換入金額` | `Number` | 換匯專用：換入金額 |
| `備註` | `Text` | 交易備註與通知記帳原始內容 |

> 本地專屬欄位（如營業人名稱、統編、地址）僅存於本機 SQLite，同步拉取時會自動保留不被覆寫。

## 跨 App 收據匯入介面（Android Protocol v3）

供同簽章外部 App（例如發票／收據管理工具）以無頭方式批次寫入帳務。

- **Authority**：`com.jasonhong.equitytracker.receipt.import`
- **Method**：`import_receipts_batch`
- **Permission**：`com.jasonhong.equitytracker.permission.IMPORT_RECEIPTS`（`protectionLevel="signature"`，呼叫端須與 EquityTracker 使用相同簽章）

### Input Bundle（嚴格驗證）

| Key | 型別 | 說明 |
| :--- | :--- | :--- |
| `schema_version` | `Int` | 必填，必須精確等於 `3` |
| `payloads_json` | `String` | 必填，標準 JSON Array |
| `import_mode` | `String` | 必填，`DEDUPLICATE`（依來源與冪等鍵去重）或 `FORCE_INSERT`（略過去重強制入帳） |

`payloads_json` 單筆元素格式：

```json
{
  "idempotencyKey": "AB12345678",
  "title": "店家名稱",
  "merchantInfo": {
    "name": "店家名稱",
    "taxId": "12345678",
    "address": "營業地址"
  },
  "date": "2026-11-05T12:00:00",
  "items": [
    { "name": "品項名稱", "amount": 95.0, "quantity": 1 }
  ]
}
```

### Output Bundle

| Key | 型別 | 說明 |
| :--- | :--- | :--- |
| `status` | `String` | `OK` 或 `ERROR` |
| `error_message` | `String` | 僅於 `ERROR` 時回傳錯誤原因 |
| `results_json` | `String` | 僅於 `OK` 時回傳，JSON Array，每筆包含 `index`、`idempotencyKey`、`status`（`IMPORTED` / `ALREADY_EXISTS` / `FAILED`）、`insertedCount`、`error` |

## 開發與建置

### 環境需求

- Flutter / Dart SDK `>= 3.10.4`
- Android SDK（JDK 17）或 iOS Xcode 開發環境

### 常用指令

```bash
# 安裝依賴
flutter pub get

# 啟動開發執行
flutter run

# 執行單元與 Widget 測試
flutter test

# 打包 Android Release APK（推薦依 ABI 拆分並保留動態圖示）
flutter build apk --split-per-abi --no-tree-shake-icons

# 打包 iOS IPA
flutter build ipa
```

Android APK 產出路徑位於 `build/app/outputs/flutter-apk/`，一般現代裝置分發 `app-arm64-v8a-release.apk` 即可。

## GitHub Release 發布流程

1. 更新 `pubspec.yaml` 中的 `version`（例如 `1.0.1+8015`）。
2. 執行 `flutter build apk --split-per-abi --no-tree-shake-icons` 產出安裝檔。
3. 於 GitHub 建立新 Release，Tag 版本需高於前一版（例如 `v1.0.1`）。
4. 上傳對應 APK 至 Release 附件並發布，App 內建更新檢查即可偵測並下載。
