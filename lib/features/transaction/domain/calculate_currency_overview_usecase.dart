import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 單幣別全期餘額與收支摘要（`totalBalance` 含換匯進出；`totalIncome` / `totalExpense` 不含換匯）。
class CurrencyTotalSummary {
  final Money totalBalance;
  final Money totalIncome;
  final Money totalExpense;

  const CurrencyTotalSummary({
    required this.totalBalance,
    required this.totalIncome,
    required this.totalExpense,
  });

  factory CurrencyTotalSummary.zero(String currencyCode) => CurrencyTotalSummary(
        totalBalance: Money.zero(currencyCode),
        totalIncome: Money.zero(currencyCode),
        totalExpense: Money.zero(currencyCode),
      );
}

/// 單幣別首頁總覽模型（結合全期持有餘額與當月收支）。
class CurrencyOverview {
  final String currencyCode;
  final Money totalBalance;
  final Money totalIncome;
  final Money totalExpense;
  final Money monthlyBalance;
  final Money monthlyIncome;
  final Money monthlyExpense;

  const CurrencyOverview({
    required this.currencyCode,
    required this.totalBalance,
    required this.totalIncome,
    required this.totalExpense,
    required this.monthlyBalance,
    required this.monthlyIncome,
    required this.monthlyExpense,
  });

  factory CurrencyOverview.zero(String currencyCode) => CurrencyOverview(
        currencyCode: currencyCode,
        totalBalance: Money.zero(currencyCode),
        totalIncome: Money.zero(currencyCode),
        totalExpense: Money.zero(currencyCode),
        monthlyBalance: Money.zero(currencyCode),
        monthlyIncome: Money.zero(currencyCode),
        monthlyExpense: Money.zero(currencyCode),
      );
}

/// 純函式計算引擎：彙總指定幣別之當月收支並與全期餘額組裝為 [CurrencyOverview]。
/// 嚴格排除 `exchange` 於收支統計之外，確保 `monthlyBalance = monthlyIncome - monthlyExpense`。
class CalculateCurrencyOverviewUseCase {
  const CalculateCurrencyOverviewUseCase();

  CurrencyOverview execute({
    required String currencyCode,
    required CurrencyTotalSummary totalSummary,
    required List<TransactionModel> monthlyTransactions,
  }) {
    var monthlyIncome = Money.zero(currencyCode);
    var monthlyExpense = Money.zero(currencyCode);

    for (final tx in monthlyTransactions) {
      if (tx.isExchange) continue;
      if (tx.money.currencyCode != currencyCode) continue;

      if (tx.type == TransactionType.income) {
        monthlyIncome = monthlyIncome + tx.money;
      } else if (tx.type == TransactionType.expense) {
        monthlyExpense = monthlyExpense + tx.money;
      }
    }

    return CurrencyOverview(
      currencyCode: currencyCode,
      totalBalance: totalSummary.totalBalance,
      totalIncome: totalSummary.totalIncome,
      totalExpense: totalSummary.totalExpense,
      monthlyBalance: monthlyIncome - monthlyExpense,
      monthlyIncome: monthlyIncome,
      monthlyExpense: monthlyExpense,
    );
  }
}
