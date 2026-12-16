import 'package:equity_tracker/core/currency/money.dart';

/// 單筆交易的局部欄位更新規格 (Value Object)
///
/// 僅針對非 null（或顯式 [clearNote] = true）的欄位產生 SQL SET 子句，
/// 嚴格確保未指定之欄位（包含 merchantName/taxId/address、未異動備註等）維持原狀。
class TransactionPatch {
  final int transactionId;
  final String? title;
  final String? note;
  final bool clearNote;
  final Money? money;
  final String? categoryId;
  final DateTime? date;

  const TransactionPatch({
    required this.transactionId,
    this.title,
    this.note,
    this.clearNote = false,
    this.money,
    this.categoryId,
    this.date,
  });

  bool get hasChanges =>
      title != null ||
      note != null ||
      clearNote ||
      money != null ||
      categoryId != null ||
      date != null;
}
