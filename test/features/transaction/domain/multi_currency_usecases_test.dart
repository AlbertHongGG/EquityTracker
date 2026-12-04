import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/stats/domain/calculate_category_stats_usecase.dart';
import 'package:equity_tracker/features/stats/domain/calculate_monthly_trend_usecase.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_daily_totals_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/transaction_usecases.dart';

void main() {
  final day1 = DateTime(2026, 12, 1, 12, 0);
  final day2 = DateTime(2026, 12, 2, 18, 0);

  final sampleCategories = [
    CategoryModel(
      id: 'cat_salary',
      name: '薪水',
      iconCodePoint: 1,
      colorValue: 0xFF00AA00,
      type: TransactionType.income,
      isSystem: true,
      isEnabled: true,
    ),
    CategoryModel(
      id: 'cat_food',
      name: '伙食',
      iconCodePoint: 2,
      colorValue: 0xFFFF8800,
      type: TransactionType.expense,
      isSystem: true,
      isEnabled: true,
    ),
  ];

  // 情境：薪水 +50,000 TWD、吃飯 -10,000 TWD、換匯 20,000 TWD -> 95,000 JPY、拉麵 -2,000 JPY
  final sampleTransactions = [
    TransactionModel.income(
      id: 1,
      title: '薪水',
      money: Money(minorUnits: 50000, currencyCode: 'TWD'),
      categoryId: 'cat_salary',
      date: day1,
      createdAt: day1,
    ),
    TransactionModel.expense(
      id: 2,
      title: '聚餐',
      money: Money(minorUnits: 10000, currencyCode: 'TWD'),
      categoryId: 'cat_food',
      date: day1,
      createdAt: day1,
    ),
    TransactionModel.exchange(
      id: 3,
      title: '台銀結匯',
      spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
      received: Money(minorUnits: 95000, currencyCode: 'JPY'),
      date: day2,
      createdAt: day2,
    ),
    TransactionModel.expense(
      id: 4,
      title: '一蘭拉麵',
      money: Money(minorUnits: 2000, currencyCode: 'JPY'),
      categoryId: 'cat_food',
      date: day2,
      createdAt: day2,
    ),
  ];

  group('FilterTransactionsUseCase', () {
    test('includes exchange on both spent and received currency tabs', () {
      final useCase = FilterTransactionsUseCase();

      final twdList = useCase.execute(
        transactions: sampleTransactions,
        currencyCode: 'TWD',
      );
      expect(twdList.map((e) => e.id), [1, 2, 3]);

      final jpyList = useCase.execute(
        transactions: sampleTransactions,
        currencyCode: 'JPY',
      );
      expect(jpyList.map((e) => e.id), [3, 4]);
    });
  });

  group('CalculateCurrencyOverviewUseCase & CalculateDailyTotalsUseCase', () {
    test('excludes exchange from monthly income/expense and daily net', () {
      const overviewUseCase = CalculateCurrencyOverviewUseCase();
      final twdTotalSummary = CurrencyTotalSummary(
        totalBalance: Money(minorUnits: 20000, currencyCode: 'TWD'),
        totalIncome: Money(minorUnits: 50000, currencyCode: 'TWD'),
        totalExpense: Money(minorUnits: 10000, currencyCode: 'TWD'),
      );

      final twdOverview = overviewUseCase.execute(
        currencyCode: 'TWD',
        totalSummary: twdTotalSummary,
        monthlyTransactions: sampleTransactions,
      );

      expect(twdOverview.totalBalance.minorUnits, 20000);
      expect(twdOverview.monthlyIncome.minorUnits, 50000);
      expect(twdOverview.monthlyExpense.minorUnits, 10000);
      expect(twdOverview.monthlyBalance.minorUnits, 40000);

      const dailyUseCase = CalculateDailyTotalsUseCase();
      // day2 在 TWD 下僅有一筆換匯，應回傳 null（不把換匯當日支出）
      final day2Twd = dailyUseCase.execute(
        transactions: [sampleTransactions[2]],
        currencyCode: 'TWD',
      );
      expect(day2Twd, isNull);

      // day2 在 JPY 下有換匯 + 拉麵 -2000，日小計僅算拉麵 -2000
      final day2Jpy = dailyUseCase.execute(
        transactions: [sampleTransactions[2], sampleTransactions[3]],
        currencyCode: 'JPY',
      );
      expect(day2Jpy, Money(minorUnits: -2000, currencyCode: 'JPY'));
    });
  });

  group('Stats UseCases isolate currency and exclude exchange', () {
    test('CalculateCategoryStatsUseCase strictly filters by currency and excludes exchange', () {
      final useCase = CalculateCategoryStatsUseCase();

      final twdExpenseStats = useCase.execute(
        transactions: sampleTransactions,
        allCategories: sampleCategories,
        type: TransactionType.expense,
        currencyCode: 'TWD',
      );
      expect(twdExpenseStats, hasLength(1));
      expect(twdExpenseStats.first.totalMoney.minorUnits, 10000);
      expect(twdExpenseStats.first.percentage, 1.0);

      final jpyIncomeStats = useCase.execute(
        transactions: sampleTransactions,
        allCategories: sampleCategories,
        type: TransactionType.income,
        currencyCode: 'JPY',
      );
      expect(jpyIncomeStats, isEmpty);
    });

    test('CalculateMonthlyTrendUseCase computes majorUnits per currency and excludes exchange', () {
      final useCase = CalculateMonthlyTrendUseCase();

      final jpyTrend = useCase.execute(
        transactions: sampleTransactions,
        month: DateTime(2026, 12),
        currencyCode: 'JPY',
      );
      expect(jpyTrend.incomeData, isEmpty);
      expect(jpyTrend.expenseData, {2: 2000.0});
    });
  });
}
