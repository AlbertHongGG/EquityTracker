import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class FilterTransactionsUseCase {
  List<TransactionModel> execute({
    required List<TransactionModel> transactions,
    String? currencyCode,
    TransactionType? type,
    List<String> categoryIds = const [],
    DateTime? startDate,
    DateTime? endDate,
    DateTime? selectedMonth,
    String? searchQuery,
  }) {
    final normalizedCurrency = currencyCode != null
        ? CurrencyRegistry.of(currencyCode).code
        : null;

    return transactions.where((t) {
      // 1. Currency Filter（換匯交易同時匹配換出與換入端）
      if (normalizedCurrency != null && !t.involvesCurrency(normalizedCurrency)) {
        return false;
      }

      // 2. Type Filter
      if (type != null && t.type != type) {
        return false;
      }

      // 3. Category Filter
      if (categoryIds.isNotEmpty &&
          (t.categoryId == null || !categoryIds.contains(t.categoryId))) {
        return false;
      }

      // 4. Date Range Filter
      if (startDate != null && t.date.isBefore(startDate)) {
        return false;
      }
      if (endDate != null &&
          t.date.isAfter(endDate.add(const Duration(days: 1)))) {
        return false;
      }

      // 5. Monthly Filter
      if (startDate == null && endDate == null && selectedMonth != null) {
        if (t.date.year != selectedMonth.year ||
            t.date.month != selectedMonth.month) {
          return false;
        }
      }

      // 6. Search Query Filter
      if (searchQuery != null && searchQuery.isNotEmpty) {
        final query = searchQuery.toLowerCase();
        final titleMatch = t.title?.toLowerCase().contains(query) ?? false;
        final noteMatch = t.note?.toLowerCase().contains(query) ?? false;
        if (!titleMatch && !noteMatch) {
          return false;
        }
      }

      return true;
    }).toList();
  }
}

class GroupTransactionsByDateUseCase {
  Map<DateTime, List<TransactionModel>> execute(
    List<TransactionModel> transactions,
  ) {
    final Map<DateTime, List<TransactionModel>> grouped = {};
    for (final tx in transactions) {
      final date = DateTime(tx.date.year, tx.date.month, tx.date.day);
      grouped.putIfAbsent(date, () => []).add(tx);
    }
    return grouped;
  }
}

class CalculateMonthlyTotalsUseCase {
  Map<TransactionType, Money> execute({
    required List<TransactionModel> transactions,
    required String currencyCode,
  }) {
    final code = CurrencyRegistry.of(currencyCode).code;
    var totalIncome = Money.zero(code);
    var totalExpense = Money.zero(code);

    for (final t in transactions) {
      if (t.money.currencyCode != code) continue;
      if (t.type == TransactionType.income) {
        totalIncome += t.money;
      } else if (t.type == TransactionType.expense) {
        totalExpense += t.money;
      }
    }

    return {
      TransactionType.income: totalIncome,
      TransactionType.expense: totalExpense,
    };
  }
}
