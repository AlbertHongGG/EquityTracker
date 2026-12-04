import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 單日收支小計計算器（排除換匯交易；若當日僅有換匯則回傳 `null` 表示無收支小計）。
class CalculateDailyTotalsUseCase {
  const CalculateDailyTotalsUseCase();

  Money? execute({
    required List<TransactionModel> transactions,
    required String currencyCode,
  }) {
    var net = Money.zero(currencyCode);
    var hasIncomeOrExpense = false;

    for (final tx in transactions) {
      if (tx.isExchange) continue;
      if (tx.money.currencyCode != currencyCode) continue;

      hasIncomeOrExpense = true;
      if (tx.type == TransactionType.income) {
        net = net + tx.money;
      } else if (tx.type == TransactionType.expense) {
        net = net - tx.money;
      }
    }

    return hasIncomeOrExpense ? net : null;
  }
}
