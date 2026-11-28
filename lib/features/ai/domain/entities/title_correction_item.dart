/// 發票項目名稱修正前後對照項目 (Value Object)
class TitleCorrectionItem {
  final int transactionId;
  final String oldTitle;
  final String newTitle;
  final String? note;
  final int amount;
  final String categoryId;
  final DateTime date;
  final String? reason;

  const TitleCorrectionItem({
    required this.transactionId,
    required this.oldTitle,
    required this.newTitle,
    this.note,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.reason,
  });

  @override
  String toString() =>
      'TitleCorrectionItem(id: $transactionId, $oldTitle -> $newTitle)';
}
