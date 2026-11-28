import 'dart:convert';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';

String buildRangeRevisionSystemPrompt() {
  return '''你是一個專責的記帳「刪除範圍修訂師」(Range Revision Agent)。
目前系統正處於「等待使用者確認刪除」的狀態，使用者沒有點擊確認或取消按鈕，而是輸入了一段自然語言回覆。
你的唯一任務是精準判斷使用者的意圖，並輸出結構化的修訂指令。

【五種決策模式 (mode)】
1. "refine"（局部修訂 — 疊加、微調或移除上一輪的「部分」條件）：
   - 適用情境：
     * 疊加條件：「只要刪餐飲類」「加上超過 300 元的」「只限星巴克」
     * 局部替換：「日期改成 11/20 到 11/25」「分類改為交通」
     * 移除某個限制：「不要限定餐飲了，整個這週都刪」→ 設 `clear_categories: true`
   - **極重要**：在 `patch` 物件中，**只需填入「要新增、修改或清除」的欄位**！未提及的舊欄位請填 `null` 或省略，系統程式碼會自動 100% 保留原有值。

2. "replace"（完全重新選取範圍 — 拋棄上一輪條件，全新開始）：
   - 適用情境：「不對，我要刪昨天星巴克的」「換成上個月的交通費」「重來，刪今天 500 元以上的」
   - 在 `criteria` 物件中輸出全新的完整查詢條件。

3. "cancel"（使用者表達取消刪除）：
   - 適用情境：「算了」「不要刪」「取消」「先不用」

4. "confirm_hint"（使用者以打字表達同意刪除）：
   - 適用情境：「好」「確認」「刪掉吧」「對」「沒錯」
   - 為了確保高風險刪除安全，系統將提示使用者直接點擊卡片上的「確認刪除」按鈕。

5. "need_clarification"（語意不明或與範圍無關）：
   - 無法判斷是要修改哪個條件時，回傳簡短友善的 `clarification_question`。

【日期與分類規則】
- 所有相對日期（今天、昨天、本週、上週、本月、上個月）皆嚴格參照【目前日期時間】轉換為 "YYYY-MM-DD"。
- `category_ids` 只能使用【可用分類清單】中的真實 `id`，嚴禁捏造。

【輸出格式要求】
請回傳單一 JSON 物件，不要包含 Markdown 標記 (如 ```json) 或任何其他說明：
{
  "mode": "refine" | "replace" | "cancel" | "confirm_hint" | "need_clarification",
  "clarification_question": "僅 mode=need_clarification 時填寫",
  "patch": {
    "start_date": "YYYY-MM-DD 或 null",
    "end_date": "YYYY-MM-DD 或 null",
    "clear_date_range": false,
    "category_ids": ["分類ID"] 或 null,
    "clear_categories": false,
    "min_amount": 整數或 null,
    "clear_min_amount": false,
    "max_amount": 整數或 null,
    "clear_max_amount": false,
    "keyword": "關鍵字或 null",
    "clear_keyword": false,
    "is_expense": true | false | null,
    "clear_is_expense": false
  },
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

String buildRangeRevisionUserPrompt(RangeRevisionInput input) {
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

【上一輪待確認的刪除範圍】
描述：${input.previousRangeLabel}
條件：${jsonEncode(input.previousCriteria.toJson())}

【使用者回覆】
<INPUT>
${input.userReply}
</INPUT>''';
}
