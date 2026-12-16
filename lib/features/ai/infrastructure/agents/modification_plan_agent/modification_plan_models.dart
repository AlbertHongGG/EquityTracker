import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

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

num? _parseNullableNum(dynamic raw) {
  if (raw is num) return raw;
  if (raw is String) return num.tryParse(raw.trim());
  return null;
}

String? _parseNullableString(dynamic raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

DateTime? _parseNullableDate(dynamic raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw.trim());
}

/// 決定論 JSON 反序列化為 [ModificationPlan]
ModificationPlan parseModificationPlanJson(Map<String, dynamic> map) {
  final status = (map['status'] as String?)?.trim().toLowerCase();
  if (status == 'need_clarification') {
    final question = _parseNullableString(map['clarification_question']) ??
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
          orderIndex: (entry['order_index'] is int)
              ? entry['order_index'] as int
              : i,
          title: _parseNullableString(entry['title']),
          note: _parseNullableString(entry['note']),
          clearNote: entry['clear_note'] == true,
          amount: _parseNullableNum(entry['amount']),
          currencyCode: _parseNullableString(entry['currency_code']),
          categoryId: _parseNullableString(entry['category_id']),
          date: _parseNullableDate(entry['date']),
          needsCategoryInference: entry['needs_category_inference'] == true,
          semanticHint: _parseNullableString(entry['semantic_hint']),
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

  // 預設為 uniform 模式
  final spec = UniformModificationSpec(
    title: _parseNullableString(rawEdit['title']),
    note: _parseNullableString(rawEdit['note']),
    clearNote: rawEdit['clear_note'] == true,
    amount: _parseNullableNum(rawEdit['amount']),
    currencyCode: _parseNullableString(rawEdit['currency_code']),
    categoryId: _parseNullableString(rawEdit['category_id']),
    date: _parseNullableDate(rawEdit['date']),
    needsCategoryInference: rawEdit['needs_category_inference'] == true,
    semanticHint: _parseNullableString(rawEdit['semantic_hint']),
  );

  return ModificationPlan(
    criteria: criteria,
    editSpec: spec,
  );
}
