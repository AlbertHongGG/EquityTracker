import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

/// 修改提案路徑決策與確定論快路徑引擎 (Domain Service)
///
/// 職責：
/// 1. 判斷本次修改是否可走「0ms 確定論快路徑」（例：單純修改金額 29→33），或需要喚起 Agent 2 進行智慧分類推論。
/// 2. 雙重保護「信用卡 / 發票 / 其他」待歸類帳目：當使用者為這類帳目指定了具體商品或店名時，自動開啟智慧分類推論。
/// 3. 為每筆交易計算「允許更動的欄位白名單 (allowedFieldsByTxId)」，供 Sanitizer 強制落實 Untouched Field Guard。
class ModificationProposalEngine {
  static const Set<String> _placeholderCategoryNames = {
    '信用卡',
    '發票',
    '其他',
    '未分類',
    'credit card',
    'invoice',
    'other',
  };

  const ModificationProposalEngine();

  bool isPlaceholderCategory(String? categoryName) {
    if (categoryName == null) return false;
    final normalized = categoryName.trim().toLowerCase();
    return _placeholderCategoryNames.contains(normalized);
  }

  /// 決定是否需要呼叫 Agent 2（ModificationProposalAgent）進行智慧分類推論
  bool shouldUseProposalAgent({
    required List<AITransactionSummary> matched,
    required ModificationEditSpec editSpec,
    required Map<String, String> categoryIdToName,
  }) {
    if (matched.isEmpty) return false;

    return switch (editSpec) {
      UniformModificationSpec s => _uniformNeedsAgent(
          matched,
          s,
          categoryIdToName,
        ),
      OrderedModificationSpec s => _orderedNeedsAgent(
          matched,
          s,
          categoryIdToName,
        ),
    };
  }

  bool _uniformNeedsAgent(
    List<AITransactionSummary> matched,
    UniformModificationSpec spec,
    Map<String, String> categoryIdToName,
  ) {
    if (spec.needsCategoryInference) return true;
    if (spec.categoryId != null) return false;

    final specifiesConcreteContent =
        (spec.title != null && spec.title!.trim().isNotEmpty) ||
            (spec.note != null && spec.note!.trim().isNotEmpty);
    if (!specifiesConcreteContent) return false;

    return matched.any(
      (tx) => isPlaceholderCategory(categoryIdToName[tx.categoryId]),
    );
  }

  bool _orderedNeedsAgent(
    List<AITransactionSummary> matched,
    OrderedModificationSpec spec,
    Map<String, String> categoryIdToName,
  ) {
    final count = matched.length < spec.items.length
        ? matched.length
        : spec.items.length;
    for (var i = 0; i < count; i++) {
      final item = spec.items[i];
      if (item.needsCategoryInference) return true;
      if (item.categoryId != null) continue;
      final specifiesConcreteContent =
          (item.title != null && item.title!.trim().isNotEmpty) ||
              (item.note != null && item.note!.trim().isNotEmpty);
      if (specifiesConcreteContent &&
          isPlaceholderCategory(categoryIdToName[matched[i].categoryId])) {
        return true;
      }
    }
    return false;
  }

  /// 計算每筆交易在本次修改中「被授權異動的欄位集合」
  ///
  /// 嚴格落實 Untouched Field Guard：未提及的欄位不加入集合，
  /// 僅在需要智慧分類推論或待歸類帳目指定了具體商品/店名時，才額外授權 `category`。
  Map<int, Set<ModificationField>> buildAllowedFieldsMap({
    required List<AITransactionSummary> matched,
    required ModificationEditSpec editSpec,
    required Map<String, String> categoryIdToName,
  }) {
    final result = <int, Set<ModificationField>>{};

    switch (editSpec) {
      case UniformModificationSpec spec:
        final baseFields = spec.explicitlyRequestedFields;
        final specifiesConcreteContent =
            baseFields.contains(ModificationField.title) ||
                baseFields.contains(ModificationField.note);
        for (final tx in matched) {
          final allowed = Set<ModificationField>.from(baseFields);
          if (specifiesConcreteContent &&
              isPlaceholderCategory(categoryIdToName[tx.categoryId])) {
            allowed.add(ModificationField.category);
          }
          result[tx.id] = allowed;
        }
      case OrderedModificationSpec spec:
        final count = matched.length < spec.items.length
            ? matched.length
            : spec.items.length;
        for (var i = 0; i < count; i++) {
          final tx = matched[i];
          final item = spec.items[i];
          final allowed = Set<ModificationField>.from(
            item.explicitlyRequestedFields,
          );
          final specifiesConcreteContent =
              allowed.contains(ModificationField.title) ||
                  allowed.contains(ModificationField.note);
          if (specifiesConcreteContent &&
              isPlaceholderCategory(categoryIdToName[tx.categoryId])) {
            allowed.add(ModificationField.category);
          }
          result[tx.id] = allowed;
        }
    }

    return result;
  }

  /// 0ms 確定論快路徑：直接將明確的修改規格轉成每筆 RawProposalPatch
  List<RawProposalPatch> buildDeterministicRawPatches({
    required List<AITransactionSummary> matched,
    required ModificationEditSpec editSpec,
  }) {
    return switch (editSpec) {
      UniformModificationSpec spec => matched
          .map(
            (tx) => RawProposalPatch(
              transactionId: tx.id,
              title: spec.title,
              note: spec.note,
              clearNote: spec.clearNote,
              amount: spec.amount,
              currencyCode: spec.currencyCode,
              categoryId: spec.categoryId,
              date: spec.date,
            ),
          )
          .toList(growable: false),
      OrderedModificationSpec spec => [
          for (var i = 0; i < matched.length && i < spec.items.length; i++)
            RawProposalPatch(
              transactionId: matched[i].id,
              title: spec.items[i].title,
              note: spec.items[i].note,
              clearNote: spec.items[i].clearNote,
              amount: spec.items[i].amount,
              currencyCode: spec.items[i].currencyCode,
              categoryId: spec.items[i].categoryId,
              date: spec.items[i].date,
            ),
        ],
    };
  }
}
