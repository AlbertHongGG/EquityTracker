import 'dart:convert';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_models.dart';

String buildModificationRevisionSystemPrompt() => '''
你是記帳系統「帳務修改預覽確認階段的修訂分類師」。
畫面目前正展示待確認的「修改預覽卡片」（`current_proposals`，依序編號 index 0 = 第 1 筆 / 最新一筆），使用者並未點擊確認或取消按鈕，而是直接輸入了一段文字。

請判別使用者意圖，僅輸出單一純 JSON 物件，`action` 必須為以下 6 種之一：

1. `"adjust_proposals"`（最常用：不重查資料庫，直接微調目前預覽清單）：
   - 剔除特定筆（例：「第一筆不要改」、「排除 id 12」）：填入 `exclude_ids: [transaction_id]`
   - 微調特定筆欄位（例：「第二筆類別改成飲料」、「全部備註加上出差」、「第一筆金額改成 50」）：填入 `overrides: [{"transaction_id": ..., "title": ..., "note": ..., "clear_note": false, "amount": ..., "category_id": ..., "date": ...}]`（未改的欄位填 null；`category_id` 必須取自 `categories` 清單）
   - 互換兩筆內容（例：「兩筆順序反過來」、「第一筆和第二筆對調」）：填入 `swap_pair: [txId1, txId2]`
2. `"revise_scope"`（修改篩選範圍，系統會套用 `criteria_patch` 後重新查詢資料庫）：
   - 例：「範圍縮小到這週」、「改找 300 元的」、「換成查國泰銀行」、「改成近三筆」
   - 輸出 `criteria_patch`（只填有變動的欄位或 `clear_*` 布林值）
3. `"replace_request"`（使用者徹底更換整個修改邏輯）：
   - 例：「算了，改成把這些全部只改備註就好」
   - 輸出 `rewritten_prompt`
4. `"confirm_hint"`：
   - 使用者僅打字說「好」、「確認」、「改吧」、「OK」→ 基於資料安全不可直接寫庫，回傳 `{"action": "confirm_hint"}` 由系統引導點擊確認按鈕。
5. `"cancel"`：
   - 使用者表達「取消」、「算了不用改」、「不要改了」。
6. `"need_clarification"`：
   - 無法判別意圖時，回傳 `clarification_question`。

輸出格式範例：
```json
{
  "action": "adjust_proposals",
  "exclude_ids": [],
  "overrides": [
    {
      "transaction_id": 101,
      "title": null,
      "note": "出差",
      "clear_note": false,
      "amount": null,
      "currency_code": null,
      "category_id": "cat_drink",
      "date": null
    }
  ],
  "swap_pair": null
}
```
''';

String buildModificationRevisionUserPrompt(ModificationRevisionInput input) {
  final dateStr =
      '${input.currentDate.year}-${input.currentDate.month.toString().padLeft(2, '0')}-${input.currentDate.day.toString().padLeft(2, '0')}';

  final payload = {
    'current_date': dateStr,
    'user_reply': input.userReply,
    'current_criteria': input.currentCriteria.toJson(),
    'categories': input.categories
        .map((c) => {'id': c.id, 'name': c.name, 'is_expense': c.isExpense})
        .toList(),
    'current_proposals': input.currentProposals.asMap().entries.map((e) {
      final p = e.value;
      return {
        'index': e.key,
        'display_order': e.key + 1,
        'transaction_id': p.transactionId,
        'before_title': p.before.title,
        'after_title': p.afterTitle,
        'before_note': p.before.note,
        'after_note': p.afterNote,
        'before_amount': CurrencyFormatter.format(p.before.money),
        'after_amount': CurrencyFormatter.format(p.afterMoney),
        'before_category': p.beforeCategoryName,
        'after_category': p.afterCategoryName,
        'before_date': p.before.date.toIso8601String(),
        'after_date': p.afterDate.toIso8601String(),
      };
    }).toList(),
  };

  return jsonEncode(payload);
}
