import 'package:equity_tracker/core/currency/money.dart';

/// AI 領域跨界局部交易更新 DTO (Value Object)
///
/// 供 [ILedgerGateway.batchUpdateTransactions] 使用，
/// 僅帶入實際需要變更的欄位；`null` 代表維持原值不變，`clearNote: true` 代表顯式清空備註。
class AITransactionUpdate {
  final int transactionId;
  final String? title;
  final String? note;
  final bool clearNote;
  final Money? money;
  final String? categoryId;
  final DateTime? date;

  const AITransactionUpdate({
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

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AITransactionUpdate &&
        other.transactionId == transactionId &&
        other.title == title &&
        other.note == note &&
        other.clearNote == clearNote &&
        other.money == money &&
        other.categoryId == categoryId &&
        other.date == date;
  }

  @override
  int get hashCode => Object.hash(
        transactionId,
        title,
        note,
        clearNote,
        money,
        categoryId,
        date,
      );
}
