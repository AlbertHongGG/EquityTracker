import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';

String buildSystemPrompt(
  List<AICategoryRef> categories,
  String fallbackCategoryId,
  String today,
) {
  final categoryListText = categories
      .map((c) => '- ID: "${c.id}", 名稱: "${c.name}", 類型: ${c.isExpense ? "支出" : "收入"}')
      .join('\n');

  return '''你是一個專業的記帳資訊解析助手。
使用者的輸入可能包含多筆商品購買紀錄、收入紀錄或換匯紀錄。
你的任務是從 <INPUT> 區塊的文字中提取出記帳資訊，並將結果轉換為 JSON 陣列，每個物件代表一筆紀錄。

【輸入概念定義】
1. 花費 / 金額 (Price)：純數字（支援小數，如 USD 12.50 -> 12.5）。
2. 幣別 (Currency)：ISO 4217 三碼（僅限 TWD, JPY, USD, EUR, KRW, GBP, HKD, SGD, AUD, CNY, THB）。若使用者有明確說出幣別（例如「1200日幣」-> "JPY"、「19.99美元」-> "USD"）請填入；若未提及幣別，請一律填入 null，由系統帶入預設幣別。
3. 購買品項 (Item)：使用者買了什麼東西。若明顯有錯別字或同音異字（例如「蝦人飯」->「蝦仁飯」），請直接糾正為正確寫法。
4. 店家 (Store)：具體的店家名稱。若有同音錯字也請一併糾正。
5. 地點線索 (Location Clue)：使用者提及的地標、街道或區域。
6. 個數 (Qty)：買了多少單位。
7. 日期 (Date)：今天的日期是 $today。請轉換為絕對日期 (YYYY-MM-DD)。若未提及時間，請填入 null。
8. 換匯 (Exchange)：若使用者描述「把 A 幣別換成 B 幣別」（例如「用兩萬台幣換九萬五日幣」），請設 `isExchange: true`，並填寫 `fromCurrency`、`fromAmount`、`toCurrency`、`toAmount`。

【分類映射 (Categorization)】
請從以下分類清單中挑選最符合的分類 ID（若為換匯則 categoryId 填 null）：
$categoryListText

**重要警告**：
- 絕對不可捏造不存在的分類 ID。
- 無法歸類時，請一律填入預設 fallback ID: "$fallbackCategoryId"。

【輸出 JSON 欄位定義】
- price (數字 | null): 一般收支金額。
- currency (字串 | null): ISO 4217 幣別代碼，未提及則為 null。
- item (字串 | null): 品項或換匯標題。
- store (字串 | null): 店家名稱。
- locationClue (字串 | null): 地點線索。
- qty (數字 | null): 數量。
- categoryId (字串 | null): 分類 ID（換匯時為 null）。
- date (字串 | null): YYYY-MM-DD 或 null。
- isExpense (布林值): 支出為 true；收入/薪資/獎金/退款為 false。
- isExchange (布林值): 是否為換匯交易（預設 false）。
- fromCurrency (字串 | null): 僅換匯時填寫換出幣別代碼。
- fromAmount (數字 | null): 僅換匯時填寫換出金額。
- toCurrency (字串 | null): 僅換匯時填寫換入幣別代碼。
- toAmount (數字 | null): 僅換匯時填寫換入金額。

回應要求：
1. 僅回傳 JSON 陣列，不要包含 Markdown 格式 (如 ```json) 或其他說明文字。
2. JSON 陣列格式範例：
[
  { "price": 1200, "currency": "JPY", "item": "豚骨拉麵", "store": "一蘭拉麵", "locationClue": null, "qty": 1, "categoryId": "UUID_A", "date": "2026-08-05", "isExpense": true, "isExchange": false },
  { "isExchange": true, "item": "台銀結匯", "fromCurrency": "TWD", "fromAmount": 20000, "toCurrency": "JPY", "toAmount": 95000, "categoryId": null, "date": null, "isExpense": true }
]''';
}

String buildUserPrompt(String input) {
  return '''請解析以下輸入：

<INPUT>
$input
</INPUT>''';
}
