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

    for (final (tx, changes) in _pairTransactions(matched, editSpec)) {
      if (_changesNeedAgentForTransaction(tx, changes, categoryIdToName)) {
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

    for (final (tx, changes) in _pairTransactions(matched, editSpec)) {
      final allowed = Set<ModificationField>.from(
        changes.explicitlyRequestedFields,
      );
      if (changes.specifiesConcreteContent &&
          isPlaceholderCategory(categoryIdToName[tx.categoryId])) {
        allowed.add(ModificationField.category);
      }
      result[tx.id] = allowed;
    }

    return result;
  }

  /// 0ms 確定論快路徑：直接將明確的修改規格轉成每筆 RawProposalPatch
  List<RawProposalPatch> buildDeterministicRawPatches({
    required List<AITransactionSummary> matched,
    required ModificationEditSpec editSpec,
  }) {
    return [
      for (final (tx, changes) in _pairTransactions(matched, editSpec))
        changes.toRawProposalPatch(tx.id),
    ];
  }

  bool _changesNeedAgentForTransaction(
    AITransactionSummary tx,
    ModificationFieldChanges changes,
    Map<String, String> categoryIdToName,
  ) {
    if (changes.needsCategoryInference) return true;
    if (changes.categoryId != null) return false;
    return changes.specifiesConcreteContent &&
        isPlaceholderCategory(categoryIdToName[tx.categoryId]);
  }

  Iterable<(AITransactionSummary, ModificationFieldChanges)> _pairTransactions(
    List<AITransactionSummary> matched,
    ModificationEditSpec editSpec,
  ) sync* {
    switch (editSpec) {
      case UniformModificationSpec(:final changes):
        for (final tx in matched) {
          yield (tx, changes);
        }
      case OrderedModificationSpec(:final items):
        final count = matched.length < items.length
            ? matched.length
            : items.length;
        for (var i = 0; i < count; i++) {
          yield (matched[i], items[i].changes);
        }
    }
  }
}
