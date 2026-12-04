import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';

class AITransactionSummary {
  final int id;
  final String title;
  final String? note;
  final Money money;
  final String categoryId;
  final DateTime date;
  final AIMerchantInfo merchantInfo;

  const AITransactionSummary({
    required this.id,
    required this.title,
    this.note,
    required this.money,
    required this.categoryId,
    required this.date,
    this.merchantInfo = const AIMerchantInfo.empty(),
  });

  @override
  String toString() =>
      'AITransactionSummary(id: $id, title: $title, money: $money, categoryId: $categoryId)';
}
