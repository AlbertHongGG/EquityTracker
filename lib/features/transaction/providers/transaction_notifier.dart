import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_daily_totals_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/frequent_suggestion.dart';
import 'package:equity_tracker/features/transaction/domain/transaction_usecases.dart';

// --- UseCase Providers ---

final filterTransactionsUseCaseProvider =
    Provider<FilterTransactionsUseCase>((ref) {
  return FilterTransactionsUseCase();
});

final groupTransactionsByDateUseCaseProvider =
    Provider<GroupTransactionsByDateUseCase>((ref) {
  return GroupTransactionsByDateUseCase();
});

final calculateMonthlyTotalsUseCaseProvider =
    Provider<CalculateMonthlyTotalsUseCase>((ref) {
  return CalculateMonthlyTotalsUseCase();
});

final calculateCurrencyOverviewUseCaseProvider =
    Provider<CalculateCurrencyOverviewUseCase>((ref) {
  return const CalculateCurrencyOverviewUseCase();
});

final calculateDailyTotalsUseCaseProvider =
    Provider<CalculateDailyTotalsUseCase>((ref) {
  return const CalculateDailyTotalsUseCase();
});

// --- Selected Currency Scope (首頁與統計頁共用) ---

class SelectedCurrencyNotifier extends Notifier<String> {
  @override
  String build() {
    final settingsAsync = ref.watch(settingsNotifierProvider);
    return settingsAsync.value?.primaryCurrencyCode ??
        CurrencyRegistry.defaultPrimaryCode;
  }

  void select(String currencyCode) {
    state = CurrencyRegistry.of(currencyCode).code;
  }
}

final selectedCurrencyProvider =
    NotifierProvider<SelectedCurrencyNotifier, String>(
  SelectedCurrencyNotifier.new,
);

/// 帳本實際持有的幣別清單（主幣別若存在則置頂，其餘僅列資料庫實際有紀錄之幣別；若帳本為空則保底主幣別）。
final activeCurrencyCodesProvider = FutureProvider<List<String>>((ref) async {
  // 監聽交易清單異動，有新外幣寫入時即時刷新
  ref.watch(transactionListProvider);
  final settings = ref.watch(settingsNotifierProvider).value;
  final primary =
      settings?.primaryCurrencyCode ?? CurrencyRegistry.defaultPrimaryCode;
  final dbCodes =
      await ref.watch(transactionRepositoryProvider).getActiveCurrencyCodes();

  if (dbCodes.isEmpty) {
    return [primary];
  }

  final dbSet = dbCodes.toSet();
  final ordered = <String>[];
  if (dbSet.contains(primary)) {
    ordered.add(primary);
  }
  for (final currency in CurrencyRegistry.supported) {
    if (dbSet.contains(currency.code) && !ordered.contains(currency.code)) {
      ordered.add(currency.code);
    }
  }
  for (final code in dbCodes) {
    if (!ordered.contains(code)) {
      ordered.add(code);
    }
  }
  return ordered;
});

// --- Filter State ---

class TransactionFilter {
  final TransactionType? type;
  final List<String> categoryIds;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? searchQuery;

  TransactionFilter({
    this.type,
    this.categoryIds = const [],
    this.startDate,
    this.endDate,
    this.searchQuery,
  });

  TransactionFilter copyWith({
    TransactionType? type,
    List<String>? categoryIds,
    DateTime? startDate,
    DateTime? endDate,
    String? searchQuery,
  }) {
    return TransactionFilter(
      type: type ?? this.type,
      categoryIds: categoryIds ?? this.categoryIds,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class TransactionFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => TransactionFilter();

  void update(TransactionFilter filter) {
    state = filter;
  }
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionFilter>(
  TransactionFilterNotifier.new,
);

class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();

  void update(DateTime date) {
    state = date;
  }
}

final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

// --- UI Notifier ---

class TransactionList extends AsyncNotifier<List<TransactionModel>> {
  @override
  Future<List<TransactionModel>> build() async {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final selectedCurrency = ref.watch(selectedCurrencyProvider);
    return await ref
        .read(transactionRepositoryProvider)
        .getTransactionsByMonth(selectedMonth, currencyCode: selectedCurrency);
  }

  Future<TransactionModel> addTransaction(TransactionModel transaction) async {
    final config = ref.read(notionConfigControllerProvider);
    var toInsert = transaction;
    if (config.isEnabled) {
      toInsert = toInsert.copyWith(syncStatus: SyncStatus.pendingCreate);
    }

    try {
      final repo = ref.read(transactionRepositoryProvider);
      final insertedId = await repo.insertTransaction(toInsert);
      final transactionWithId = toInsert.copyWith(id: insertedId);

      if (config.isEnabled) {
        ref.read(notionSyncServiceProvider).schedulePush();
      }

      final freshList = await repo.getTransactionsByMonth(
        ref.read(selectedMonthProvider),
        currencyCode: ref.read(selectedCurrencyProvider),
      );
      state = AsyncData(freshList);
      return transactionWithId;
    } catch (e) {
      debugPrint('Add Transaction Error: $e');
      rethrow;
    }
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    final config = ref.read(notionConfigControllerProvider);
    var toUpdate = transaction;
    if (config.isEnabled &&
        transaction.syncStatus != SyncStatus.pendingCreate) {
      toUpdate = toUpdate.copyWith(syncStatus: SyncStatus.pendingUpdate);
    }

    try {
      await ref.read(transactionRepositoryProvider).updateTransaction(
            toUpdate,
            isNotionSyncEnabled: config.isEnabled,
          );

      if (config.isEnabled) {
        ref.read(notionSyncServiceProvider).schedulePush();
      }

      final freshList = await ref
          .read(transactionRepositoryProvider)
          .getTransactionsByMonth(
            ref.read(selectedMonthProvider),
            currencyCode: ref.read(selectedCurrencyProvider),
          );
      state = AsyncData(freshList);
    } catch (e) {
      debugPrint('Update Transaction Error: $e');
      rethrow;
    }
  }

  Future<void> deleteTransaction(int id, [String? notionId]) async {
    final config = ref.read(notionConfigControllerProvider);

    try {
      if (state.hasValue) {
        final currentList = state.value!;
        state = AsyncData(currentList.where((t) => t.id != id).toList());
      }

      await ref.read(transactionRepositoryProvider).batchDeleteTransactions(
            [id],
            isNotionSyncEnabled: config.isEnabled,
          );

      if (config.isEnabled && notionId != null && notionId.isNotEmpty) {
        ref.read(notionSyncServiceProvider).schedulePush();
      }

      final freshList = await ref
          .read(transactionRepositoryProvider)
          .getTransactionsByMonth(
            ref.read(selectedMonthProvider),
            currencyCode: ref.read(selectedCurrencyProvider),
          );
      state = AsyncData(freshList);
    } catch (e) {
      debugPrint('Delete Transaction Error: $e');
      rethrow;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
  }
}

final transactionListProvider =
    AsyncNotifierProvider<TransactionList, List<TransactionModel>>(
  TransactionList.new,
);

final transactionNotifierProvider = transactionListProvider;

// --- Derived Providers ---

final filteredTransactionsProvider =
    Provider<AsyncValue<List<TransactionModel>>>((ref) {
  final transactionsAsync = ref.watch(transactionListProvider);
  final filter = ref.watch(transactionFilterProvider);
  final selectedMonth = ref.watch(selectedMonthProvider);
  final selectedCurrency = ref.watch(selectedCurrencyProvider);
  final useCase = ref.watch(filterTransactionsUseCaseProvider);

  return transactionsAsync.whenData((transactions) {
    return useCase.execute(
      transactions: transactions,
      currencyCode: selectedCurrency,
      type: filter.type,
      categoryIds: filter.categoryIds,
      startDate: filter.startDate,
      endDate: filter.endDate,
      selectedMonth: selectedMonth,
      searchQuery: filter.searchQuery,
    );
  });
});

final monthlyTotalsProvider =
    Provider<AsyncValue<Map<TransactionType, Money>>>((ref) {
  final filteredAsync = ref.watch(filteredTransactionsProvider);
  final selectedCurrency = ref.watch(selectedCurrencyProvider);
  final useCase = ref.watch(calculateMonthlyTotalsUseCaseProvider);

  return filteredAsync.whenData((transactions) {
    return useCase.execute(
      transactions: transactions,
      currencyCode: selectedCurrency,
    );
  });
});

final groupedTransactionsProvider =
    Provider<AsyncValue<Map<DateTime, List<TransactionModel>>>>((ref) {
  final filteredAsync = ref.watch(filteredTransactionsProvider);
  final useCase = ref.watch(groupTransactionsByDateUseCaseProvider);

  return filteredAsync.whenData((transactions) {
    return useCase.execute(transactions);
  });
});

final frequentSuggestionsProvider = FutureProvider.autoDispose
    .family<List<FrequentSuggestion>, SuggestionQuery>((ref, query) async {
  await Future.delayed(const Duration(milliseconds: 150));
  final repo = ref.watch(transactionRepositoryProvider);
  return repo.searchFrequentSuggestions(query);
});
