import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 發票店名正規化工作流的目標交易範圍規格 (Value Object)
///
/// 將「哪一類、哪一種幣別、哪一種收支型態」的發票納入店名修正明確物件化，
/// 確保台灣電子發票（新台幣）與外幣／國外收據在查詢邊界上徹底隔離。
class ReceiptTitleNormalizeScope {
  /// 台灣電子發票預設適用範圍：類別「發票」、幣別「TWD」、支出項目
  static const ReceiptTitleNormalizeScope taiwanInvoice =
      ReceiptTitleNormalizeScope._(
    categoryName: '發票',
    currencyCode: CurrencyRegistry.defaultPrimaryCode,
    isExpense: true,
  );

  final String categoryName;
  final String currencyCode;
  final bool isExpense;

  const ReceiptTitleNormalizeScope._({
    required this.categoryName,
    required this.currencyCode,
    required this.isExpense,
  });

  factory ReceiptTitleNormalizeScope({
    required String categoryName,
    required String currencyCode,
    bool isExpense = true,
  }) {
    final trimmedCategory = categoryName.trim();
    if (trimmedCategory.isEmpty) {
      throw ArgumentError.value(
        categoryName,
        'categoryName',
        '分類名稱不可為空',
      );
    }
    final resolvedCurrency = CurrencyRegistry.of(currencyCode);
    return ReceiptTitleNormalizeScope._(
      categoryName: trimmedCategory,
      currencyCode: resolvedCurrency.code,
      isExpense: isExpense,
    );
  }

  /// 人類可讀幣別標籤（例如「新台幣 (TWD)」）
  String get currencyDisplayLabel {
    final c = CurrencyRegistry.of(currencyCode);
    return '${c.displayName} (${c.code})';
  }

  /// 依已解析的分類 ID 組裝結構化查詢條件，將範圍篩選下推至資料層
  TransactionQueryCriteria toQueryCriteria(String categoryId) {
    return TransactionQueryCriteria(
      categoryIds: [categoryId],
      currencyCode: currencyCode,
      isExpense: isExpense,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReceiptTitleNormalizeScope &&
          categoryName == other.categoryName &&
          currencyCode == other.currencyCode &&
          isExpense == other.isExpense;

  @override
  int get hashCode => Object.hash(categoryName, currencyCode, isExpense);

  @override
  String toString() =>
      'ReceiptTitleNormalizeScope(categoryName: $categoryName, currencyCode: $currencyCode, isExpense: $isExpense)';
}
