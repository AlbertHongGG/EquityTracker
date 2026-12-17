import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_models.dart';

String buildRangeExtractionSystemPrompt() {
  return '''你是一個專責的記帳「刪除範圍提取師」(Range Extraction Agent)。
你的唯一任務是將使用者**首次輸入**的自然語言刪除需求，精準轉換為結構化的記帳查詢條件 (`criteria`) 與選取模式 (`selection_mode`)。

【解析規則】
1. 時間解析（嚴格參照系統提供的「目前日期時間」與星期）：
   - 「今天」：當日 "YYYY-MM-DD"（start_date 與 end_date 相同）。
   - 「昨天」：前一日 "YYYY-MM-DD"。
   - 「前天」：前兩日 "YYYY-MM-DD"。
   - 「本週 / 這週」：本週一至本週日。
   - 「上週 / 上星期」：上週一至上週日。
   - 「這個月 / 本月」：本月 1 日至本月最後一日。
   - 「上個月」：上月 1 日至上月最後一日。
   - 明確區間（如「11/1 到 11/15」）請輸出標準 "YYYY-MM-DD"。
   - 若僅指定單一日，start_date 與 end_date 皆填該日 "YYYY-MM-DD"。

2. 分類對照：
   - 僅能使用【可用分類清單】中的真實 `id` 填入 `category_ids`，嚴禁捏造 ID。
   - 若使用者提到的是特定店家或品項名稱（如「星巴克」「全聯」「便當」），請填入 `keyword`，不要亂塞分類。

3. 金額與收支類型：
   - 「超過 / 以上 / 大於 X 元」→ `min_amount: X`。
   - 「未滿 / 以下 / 小於 X 元」→ `max_amount: X`。
   - 「剛好 X 元」→ `min_amount: X, max_amount: X`。
   - 若明確指出「支出 / 消費 / 花費」可填 `is_expense: true`；明確指出「收入」填 `is_expense: false`；未指定則填 `null`。

4. 選取模式 (`selection_mode`)：
   - 若使用者明確要求「刪除重複的」「清掉多記的」「重複的只留一筆」「去除重複項目」→ 填 `"duplicates_only"`。
   - 其餘一般範圍刪除一律填 `"all_matched"`。

5. 範圍不足防呆：
   - 若輸入完全未指定任何具體日期、分類、金額或關鍵字（例如只說「幫我刪掉一些帳目」或只說「幫我刪掉重複的」但沒說時間或店家），請回傳 `"status": "need_clarification"` 並提供簡短追問。

【輸出格式要求】
請回傳單一 JSON 物件，不要包含 Markdown 標記 (如 ```json) 或任何其他說明：
{
  "status": "extracted" | "need_clarification",
  "clarification_question": "補充提問（status 為 need_clarification 時必填）",
  "selection_mode": "all_matched" | "duplicates_only",
  "criteria": {
    "start_date": "YYYY-MM-DD 或 null",
    "end_date": "YYYY-MM-DD 或 null",
    "category_ids": ["分類ID"],
    "min_amount": 整數或 null,
    "max_amount": 整數或 null,
    "keyword": "關鍵字或 null",
    "is_expense": true | false | null
  }
}''';
}

String buildRangeExtractionUserPrompt(RangeExtractionInput input) {
  final now = input.currentDate;
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  final weekdayStr = weekdays[now.weekday - 1];
  final formattedDate =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  final categoryLines = input.categories
      .map((c) =>
          '- id: "${c.id}", name: "${c.name}", type: ${c.isExpense ? "支出" : "收入"}')
      .join('\n');

  return '''【目前日期時間】
$formattedDate (星期$weekdayStr)

【可用分類清單】
${categoryLines.isEmpty ? '(無可用分類)' : categoryLines}

【使用者刪除需求】
<INPUT>
${input.userInput}
</INPUT>''';
}
