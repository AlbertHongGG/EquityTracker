import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/stats/domain/daily_trend.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class MonthlyTrendResult {
  final String currencyCode;
  final List<DailyTrend> dailyTrends;
  final Map<int, double> incomeData;
  final Map<int, double> expenseData;

  const MonthlyTrendResult({
    required this.currencyCode,
    required this.dailyTrends,
    required this.incomeData,
    required this.expenseData,
  });
}

class CalculateMonthlyTrendUseCase {
  MonthlyTrendResult execute({
    required List<TransactionModel> transactions,
    required DateTime month,
    required String currencyCode,
  }) {
    final Map<int, Money> incomeByDay = {};
    final Map<int, Money> expenseByDay = {};
    final Set<int> daysWithActivity = {};

    for (final t in transactions) {
      if (t.isExchange) continue;
      if (t.money.currencyCode != currencyCode) continue;

      final day = t.date.day;
      daysWithActivity.add(day);

      if (t.type == TransactionType.income) {
        final prev = incomeByDay[day] ?? Money.zero(currencyCode);
        incomeByDay[day] = prev + t.money;
      } else if (t.type == TransactionType.expense) {
        final prev = expenseByDay[day] ?? Money.zero(currencyCode);
        expenseByDay[day] = prev + t.money;
      }
    }

    final incomeData = <int, double>{
      for (final e in incomeByDay.entries) e.key: e.value.majorUnits,
    };
    final expenseData = <int, double>{
      for (final e in expenseByDay.entries) e.key: e.value.majorUnits,
    };

    final sortedDays = daysWithActivity.toList()..sort();
    final dailyTrends = sortedDays
        .map(
          (day) => DailyTrend(
            day: day,
            income: incomeData[day] ?? 0.0,
            expense: expenseData[day] ?? 0.0,
          ),
        )
        .toList();

    return MonthlyTrendResult(
      currencyCode: currencyCode,
      dailyTrends: dailyTrends,
      incomeData: incomeData,
      expenseData: expenseData,
    );
  }
}
