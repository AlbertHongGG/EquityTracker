import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/utils/ai_json_parsers.dart';

class ModificationPlanInput {
  final String userInput;
  final DateTime currentDate;
  final List<AICategoryRef> categories;
  final List<String> clarificationHistory;

  const ModificationPlanInput({
    required this.userInput,
    required this.currentDate,
    required this.categories,
    this.clarificationHistory = const [],
  });
}

ModificationFieldChanges _parseFieldChanges(Map<String, dynamic> map) {
  return ModificationFieldChanges(
    title: AiJsonParsers.parseNonEmptyString(map['title']),
    note: AiJsonParsers.parseNonEmptyString(map['note']),
    clearNote: map['clear_note'] == true,
    amount: AiJsonParsers.parseNum(map['amount']),
    currencyCode: AiJsonParsers.parseNonEmptyString(map['currency_code']),
    categoryId: AiJsonParsers.parseNonEmptyString(map['category_id']),
    date: AiJsonParsers.parseDate(map['date']),
    needsCategoryInference: map['needs_category_inference'] == true,
    semanticHint: AiJsonParsers.parseNonEmptyString(map['semantic_hint']),
  );
}

/// 決定論 JSON 反序列化為 [ModificationPlan]
ModificationPlan parseModificationPlanJson(Map<String, dynamic> map) {
  final status = (map['status'] as String?)?.trim().toLowerCase();
  if (status == 'need_clarification') {
    final question = AiJsonParsers.parseNonEmptyString(
          map['clarification_question'],
        ) ??
        '請補充您想修改的帳務範圍與具體修改內容。';
    return ModificationPlan(
      criteria: const TransactionQueryCriteria(),
      needsClarification: true,
      clarificationQuestion: question,
    );
  }

  final rawCriteria = map['criteria'];
  final criteria = rawCriteria is Map<String, dynamic>
      ? TransactionQueryCriteria.fromJson(rawCriteria)
      : const TransactionQueryCriteria();

  final rawEdit = map['edit'];
  if (rawEdit is! Map<String, dynamic>) {
    return ModificationPlan(
      criteria: criteria,
      needsClarification: true,
      clarificationQuestion: '請說明您想將符合條件的帳務改成什麼內容（名稱、金額、類別或備註）。',
    );
  }

  final mode = (rawEdit['mode'] as String?)?.trim().toLowerCase();
  if (mode == 'ordered_per_item') {
    final rawItems = rawEdit['items'];
    if (rawItems is! List || rawItems.isEmpty) {
      return ModificationPlan(
        criteria: criteria,
        needsClarification: true,
        clarificationQuestion: '請逐一說明您希望修改的各筆消費內容。',
      );
    }

    final items = <OrderedModificationItem>[];
    for (var i = 0; i < rawItems.length; i++) {
      final entry = rawItems[i];
      if (entry is! Map<String, dynamic>) continue;
      items.add(
        OrderedModificationItem(
          orderIndex: AiJsonParsers.parseInt(entry['order_index']) ?? i,
          changes: _parseFieldChanges(entry),
        ),
      );
    }

    return ModificationPlan(
      criteria: criteria,
      editSpec: OrderedModificationSpec(
        items: List<OrderedModificationItem>.unmodifiable(items),
      ),
    );
  }

  return ModificationPlan(
    criteria: criteria,
    editSpec: UniformModificationSpec(changes: _parseFieldChanges(rawEdit)),
  );
}
