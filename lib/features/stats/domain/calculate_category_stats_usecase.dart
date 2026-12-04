import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/stats/domain/category_stat.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class CalculateCategoryStatsUseCase {
  List<CategoryStat> execute({
    required List<TransactionModel> transactions,
    required List<CategoryModel> allCategories,
    required TransactionType type,
    required String currencyCode,
  }) {
    if (type.isExchange) {
      return const [];
    }

    final Map<String, Money> categoryTotals = {};
    var totalMoney = Money.zero(currencyCode);

    for (final t in transactions) {
      if (t.type != type) continue;
      if (t.money.currencyCode != currencyCode) continue;
      final catId = t.categoryId;
      if (catId == null) continue;

      final current = categoryTotals[catId] ?? Money.zero(currencyCode);
      categoryTotals[catId] = current + t.money;
      totalMoney = totalMoney + t.money;
    }

    final List<CategoryStat> stats = [];
    for (final entry in categoryTotals.entries) {
      final cat = allCategories.firstWhere(
        (c) => c.id == entry.key,
        orElse: () => CategoryModel(
          id: 'unknown',
          name: 'Unknown',
          iconCodePoint: 0,
          colorValue: 0xFF9E9E9E,
          type: type,
          isSystem: false,
          isEnabled: true,
        ),
      );

      final percent = totalMoney.minorUnits > 0
          ? (entry.value.minorUnits / totalMoney.minorUnits)
          : 0.0;

      stats.add(
        CategoryStat(
          category: cat,
          totalMoney: entry.value,
          percentage: percent,
        ),
      );
    }

    stats.sort((a, b) => b.totalMoney.minorUnits.compareTo(a.totalMoney.minorUnits));
    return stats;
  }
}
