import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';

class AITransactionViewItem {
  final int? id;
  final String title;
  final String? note;
  final Money money;
  final Money? exchangeReceivedMoney;
  final String? categoryId;
  final String? categoryName;
  final DateTime date;
  final TransactionType type;

  const AITransactionViewItem({
    this.id,
    required this.title,
    this.note,
    required this.money,
    this.exchangeReceivedMoney,
    this.categoryId,
    this.categoryName,
    required this.date,
    this.type = TransactionType.expense,
  });

  bool get isExpense => type == TransactionType.expense;
  bool get isExchange => type == TransactionType.exchange;

  @override
  String toString() =>
      'AITransactionViewItem(id: $id, title: $title, money: $money, type: $type)';
}
