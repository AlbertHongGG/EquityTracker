import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class TransactionListState {
  final CurrencyOverview overview;
  final Map<DateTime, List<TransactionModel>> groupedTransactions;
  final bool isLoading;
  final String? errorMessage;

  const TransactionListState({
    required this.overview,
    required this.groupedTransactions,
    this.isLoading = false,
    this.errorMessage,
  });

  String get currencyCode => overview.currencyCode;
  Money get totalBalance => overview.totalBalance;
  Money get totalIncome => overview.totalIncome;
  Money get totalExpense => overview.totalExpense;
  Money get monthlyBalance => overview.monthlyBalance;
  Money get monthlyIncome => overview.monthlyIncome;
  Money get monthlyExpense => overview.monthlyExpense;

  factory TransactionListState.initial([
    String currencyCode = CurrencyRegistry.defaultPrimaryCode,
  ]) =>
      TransactionListState(
        overview: CurrencyOverview.zero(currencyCode),
        groupedTransactions: const {},
        isLoading: true,
      );
}

final transactionListControllerProvider =
    FutureProvider<TransactionListState>((ref) async {
  final selectedCurrency = ref.watch(selectedCurrencyProvider);
  final filteredTransactionsAsync = ref.watch(filteredTransactionsProvider);
  final groupedTransactionsAsync = ref.watch(groupedTransactionsProvider);

  ref.watch(transactionListProvider);

  if (filteredTransactionsAsync.hasError) {
    return TransactionListState(
      overview: CurrencyOverview.zero(selectedCurrency),
      groupedTransactions: const {},
      isLoading: false,
      errorMessage: filteredTransactionsAsync.error.toString(),
    );
  }

  if (groupedTransactionsAsync.hasError) {
    return TransactionListState(
      overview: CurrencyOverview.zero(selectedCurrency),
      groupedTransactions: const {},
      isLoading: false,
      errorMessage: groupedTransactionsAsync.error.toString(),
    );
  }

  if (!filteredTransactionsAsync.hasValue &&
      filteredTransactionsAsync.isLoading) {
    return TransactionListState.initial(selectedCurrency);
  }

  final repo = ref.watch(transactionRepositoryProvider);
  final totalSummary = await repo.getCurrencyTotalSummary(selectedCurrency);
  final overviewUseCase = ref.watch(calculateCurrencyOverviewUseCaseProvider);

  final overview = overviewUseCase.execute(
    currencyCode: selectedCurrency,
    totalSummary: totalSummary,
    monthlyTransactions: filteredTransactionsAsync.value ?? const [],
  );

  return TransactionListState(
    overview: overview,
    groupedTransactions: groupedTransactionsAsync.value ?? const {},
    isLoading: false,
  );
});
