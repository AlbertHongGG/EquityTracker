import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/data_management/migration/legacy_v2_backup_migrator.dart';
import 'package:equity_tracker/features/stats/domain/calculate_category_stats_usecase.dart';
import 'package:equity_tracker/features/stats/domain/calculate_monthly_trend_usecase.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_daily_totals_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/transaction_usecases.dart';

void main() {
  final day1 = DateTime(2026, 12, 4, 12, 0);
  final day2 = DateTime(2026, 12, 5, 19, 0);

  final categories = [
    CategoryModel(
      id: 'food',
      name: '伙食',
      iconCodePoint: 0,
      colorValue: 0xFFFF9800,
      type: TransactionType.expense,
      isSystem: true,
      isEnabled: true,
    ),
    CategoryModel(
      id: 'salary',
      name: '薪水',
      iconCodePoint: 0,
      colorValue: 0xFF009688,
      type: TransactionType.income,
      isSystem: true,
      isEnabled: true,
    ),
  ];

  final sampleTransactions = [
    TransactionModel.income(
      id: 1,
      title: '薪水',
      money: Money(minorUnits: 50000, currencyCode: 'TWD'),
      categoryId: 'salary',
      date: day1,
      createdAt: day1,
    ),
    TransactionModel.expense(
      id: 2,
      title: '午餐',
      money: Money(minorUnits: 10000, currencyCode: 'TWD'),
      categoryId: 'food',
      date: day1,
      createdAt: day1,
    ),
    TransactionModel.exchange(
      id: 3,
      title: '台幣換日幣',
      spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
      received: Money(minorUnits: 95000, currencyCode: 'JPY'),
      date: day1,
      createdAt: day1,
    ),
    TransactionModel.expense(
      id: 4,
      title: '一蘭拉麵',
      money: Money(minorUnits: 2000, currencyCode: 'JPY'),
      categoryId: 'food',
      date: day2,
      createdAt: day2,
    ),
  ];

  group('Multi-currency aggregation & exchange isolation', () {
    test('CalculateCurrencyOverviewUseCase excludes exchange from income/expense', () {
      const useCase = CalculateCurrencyOverviewUseCase();

      final twdOverview = useCase.execute(
        currencyCode: 'TWD',
        totalSummary: CurrencyTotalSummary(
          totalBalance: Money(minorUnits: 20000, currencyCode: 'TWD'),
          totalIncome: Money(minorUnits: 50000, currencyCode: 'TWD'),
          totalExpense: Money(minorUnits: 10000, currencyCode: 'TWD'),
        ),
        monthlyTransactions: sampleTransactions,
      );
      expect(twdOverview.totalBalance.minorUnits, 20000);
      expect(twdOverview.monthlyIncome.minorUnits, 50000);
      expect(twdOverview.monthlyExpense.minorUnits, 10000);
      expect(twdOverview.monthlyBalance.minorUnits, 40000);

      final jpyOverview = useCase.execute(
        currencyCode: 'JPY',
        totalSummary: CurrencyTotalSummary(
          totalBalance: Money(minorUnits: 93000, currencyCode: 'JPY'),
          totalIncome: Money(minorUnits: 0, currencyCode: 'JPY'),
          totalExpense: Money(minorUnits: 2000, currencyCode: 'JPY'),
        ),
        monthlyTransactions: sampleTransactions,
      );
      expect(jpyOverview.totalBalance.minorUnits, 93000);
      expect(jpyOverview.monthlyIncome.minorUnits, 0);
      expect(jpyOverview.monthlyExpense.minorUnits, 2000);
      expect(jpyOverview.monthlyBalance.minorUnits, -2000);
    });

    test('CalculateDailyTotalsUseCase excludes exchange and isolates currency', () {
      const useCase = CalculateDailyTotalsUseCase();
      final twdDay1 = useCase
          .execute(
            transactions: sampleTransactions.where((t) => t.date == day1).toList(),
            currencyCode: 'TWD',
          );
      expect(twdDay1?.minorUnits, 40000);

      final jpyDay1 = useCase
          .execute(
            transactions: sampleTransactions.where((t) => t.date == day1).toList(),
            currencyCode: 'JPY',
          );
      expect(jpyDay1, isNull);
    });

    test('Stats use cases calculate per-currency and exclude exchange', () {
      final catStatsTwd = CalculateCategoryStatsUseCase().execute(
        transactions: sampleTransactions,
        allCategories: categories,
        type: TransactionType.expense,
        currencyCode: 'TWD',
      );
      expect(catStatsTwd, hasLength(1));
      expect(catStatsTwd.first.totalMoney.minorUnits, 10000);

      final trendJpy = CalculateMonthlyTrendUseCase().execute(
        transactions: sampleTransactions,
        month: day1,
        currencyCode: 'JPY',
      );
      expect(trendJpy.incomeData, isEmpty);
      expect(trendJpy.expenseData, {5: 2000.0});
    });

    test('FilterTransactionsUseCase matches both sides of exchange', () {
      final filter = FilterTransactionsUseCase();
      final jpyList = filter.execute(
        transactions: sampleTransactions,
        currencyCode: 'JPY',
      );
      expect(jpyList.map((t) => t.id), [3, 4]);
    });
  });

  group('LegacyV2BackupMigrator (Phase 6 removal target)', () {
    test('migrates v2 transaction and recurring maps to TWD models', () {
      final v2TxMap = {
        'id': 1,
        'title': '便當',
        'type': 'expense',
        'amount': 120,
        'categoryId': 'food',
        'date': '2026-12-01T12:00:00.000',
        'createdAt': '2026-12-01T12:00:00.000',
      };
      final v2RecMap = {
        'id': 1,
        'title': '房租',
        'type': 'expense',
        'amount': 15000,
        'categoryId': 'food',
        'frequency': 'monthly',
        'nextDueDate': '2027-01-01T09:00:00.000',
        'isEnabled': 1,
        'createdAt': '2026-12-01T12:00:00.000',
      };

      final tx = LegacyV2BackupMigrator.migrateTransaction(v2TxMap);
      expect(tx.money, Money(minorUnits: 120, currencyCode: 'TWD'));
      expect(tx.title, '便當');

      final rec = LegacyV2BackupMigrator.migrateRecurring(v2RecMap);
      expect(rec.money, Money(minorUnits: 15000, currencyCode: 'TWD'));
      expect(rec.title, '房租');
    });
  });
}
