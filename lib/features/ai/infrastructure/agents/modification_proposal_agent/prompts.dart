import 'dart:convert';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_models.dart';

String buildModificationProposalSystemPrompt() => '''
你是專業的記帳系統「逐筆帳務修改提案與智慧分類專家」。
你會收到：
1. 使用者的修改需求與解析後的修改規格 (`edit_spec`)
2. 資料庫實際撈出的交易清單 (`matched_transactions`，已依日期由新到舊排序)
3. 系統啟用的分類清單 (`categories`)
4. 每筆交易「被授權可更動的欄位」(`allowed_fields`)

請嚴格遵守以下規則，僅輸出單一純 JSON 物件：
1. **嚴格遵守 `allowed_fields`**：只為各筆交易填寫出現在其 `allowed_fields` 內的欄位；未授權的欄位一律填 `null`（尤其不可擅自修改 `note`）。
2. **智慧分類推論**：
   - 當某筆交易授權修改 `category`（特別是原類別為「信用卡」、「發票」、「其他」等待歸類帳目，且使用者指定了具體商品/店家/用途時），必須從 `categories` 中挑選最符合消費本質的正式分類 `id`（例如：高鐵 → 交通；50嵐四季春 → 飲品或伙食；全聯舒跑 → 飲品、伙食或日用，依清單實際存在的分類挑選）。
   - `category_id` **只能**是 `categories` 內實際存在的 `id`，嚴禁捏造。
3. **口語店名正規化**：若使用者輸入有明顯常見錯字（如「50蘭」→「50嵐」），可合理修正為正確品牌名稱。
4. **有序逐筆對應**：若 `edit_spec.mode == "ordered_per_item"`，索引 0 對應 `matched_transactions[0]`（最新一筆）、索引 1 對應 `matched_transactions[1]`（第二新），依此類推。
5. **必須針對 `matched_transactions` 中每一筆紀錄直接產出提案**：後續系統會向使用者展示完整的 Before → After 預覽確認卡片供其審視、確認或排除特定筆，因此**絕不可拒絕提案或反問使用者要改哪一筆**。

輸出格式：
{
  "proposals": [
    {
      "transaction_id": 123,
      "title": "高鐵",
      "note": null,
      "clear_note": false,
      "amount": null,
      "currency_code": null,
      "category_id": "cat_traffic",
      "date": null
    }
  ]
}
''';

String buildModificationProposalUserPrompt(ModificationProposalInput input) {
  final categoryNameById = {
    for (final c in input.categories) c.id: c.name,
  };

  final editSpecJson = switch (input.editSpec) {
    UniformModificationSpec s => {
        'mode': 'uniform',
        if (s.title != null) 'title': s.title,
        if (s.note != null) 'note': s.note,
        if (s.clearNote) 'clear_note': true,
        if (s.amount != null) 'amount': s.amount,
        if (s.currencyCode != null) 'currency_code': s.currencyCode,
        if (s.categoryId != null) 'category_id': s.categoryId,
        if (s.date != null) 'date': s.date!.toIso8601String(),
        'needs_category_inference': s.needsCategoryInference,
        if (s.semanticHint != null) 'semantic_hint': s.semanticHint,
      },
    OrderedModificationSpec s => {
        'mode': 'ordered_per_item',
        'items': s.items
            .map(
              (item) => {
                'order_index': item.orderIndex,
                if (item.title != null) 'title': item.title,
                if (item.note != null) 'note': item.note,
                if (item.clearNote) 'clear_note': true,
                if (item.amount != null) 'amount': item.amount,
                if (item.currencyCode != null)
                  'currency_code': item.currencyCode,
                if (item.categoryId != null) 'category_id': item.categoryId,
                if (item.date != null) 'date': item.date!.toIso8601String(),
                'needs_category_inference': item.needsCategoryInference,
                if (item.semanticHint != null)
                  'semantic_hint': item.semanticHint,
              },
            )
            .toList(),
      },
  };

  final payload = {
    'original_request': input.originalRequest,
    if (input.clarificationHistory.isNotEmpty)
      'clarification_history': input.clarificationHistory,
    'edit_spec': editSpecJson,
    'categories': input.categories
        .map((c) => {'id': c.id, 'name': c.name, 'is_expense': c.isExpense})
        .toList(),
    'matched_transactions': input.matchedTransactions.asMap().entries.map((e) {
      final tx = e.value;
      final allowed = input.allowedFieldsByTxId[tx.id] ?? const {};
      return {
        'order_index': e.key,
        'transaction_id': tx.id,
        'title': tx.title,
        'note': tx.note,
        'amount_display': CurrencyFormatter.format(tx.money),
        'currency_code': tx.money.currencyCode,
        'category_id': tx.categoryId,
        'category_name': categoryNameById[tx.categoryId] ?? tx.categoryId,
        'date': tx.date.toIso8601String(),
        'allowed_fields': allowed.map((f) => f.name).toList(),
      };
    }).toList(),
  };

  return jsonEncode(payload);
}
