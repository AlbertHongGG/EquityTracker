import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/exchange_triad_solver.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class AddEditExchangeState {
  final String fromCurrencyCode;
  final String toCurrencyCode;
  final DateTime date;
  final String note;
  final ExchangeTriadState triad;
  final bool isSaving;
  final List<TransactionModel> recentExchanges;
  final String? error;

  const AddEditExchangeState({
    required this.fromCurrencyCode,
    required this.toCurrencyCode,
    required this.date,
    this.note = '',
    this.triad = const ExchangeTriadState.empty(),
    this.isSaving = false,
    this.recentExchanges = const [],
    this.error,
  });

  Currency get fromCurrency => CurrencyRegistry.of(fromCurrencyCode);
  Currency get toCurrency => CurrencyRegistry.of(toCurrencyCode);

  AddEditExchangeState copyWith({
    String? fromCurrencyCode,
    String? toCurrencyCode,
    DateTime? date,
    String? note,
    ExchangeTriadState? triad,
    bool? isSaving,
    List<TransactionModel>? recentExchanges,
    String? error,
  }) {
    return AddEditExchangeState(
      fromCurrencyCode: fromCurrencyCode ?? this.fromCurrencyCode,
      toCurrencyCode: toCurrencyCode ?? this.toCurrencyCode,
      date: date ?? this.date,
      note: note ?? this.note,
      triad: triad ?? this.triad,
      isSaving: isSaving ?? this.isSaving,
      recentExchanges: recentExchanges ?? this.recentExchanges,
      error: error,
    );
  }
}

class AddEditExchangeController extends Notifier<AddEditExchangeState> {
  TransactionModel? _transaction;

  @override
  AddEditExchangeState build() {
    final from = ref.read(selectedCurrencyProvider);
    return AddEditExchangeState(
      fromCurrencyCode: from,
      toCurrencyCode: _defaultCounterCurrency(from),
      date: DateTime.now(),
    );
  }

  String _defaultCounterCurrency(String fromCode) {
    final enabled =
        ref.read(settingsNotifierProvider).value?.enabledCurrencyCodes ??
            CurrencyRegistry.defaultEnabledCodes;
    for (final code in enabled) {
      if (code != fromCode) return code;
    }
    for (final c in CurrencyRegistry.supported) {
      if (c.code != fromCode) return c.code;
    }
    return 'JPY';
  }

  void init(TransactionModel? transaction) {
    _transaction = transaction;
    if (transaction != null && transaction.isExchange) {
      final initialTriad = ExchangeTriadSolver.fromInitialAmounts(
        spent: transaction.money,
        received: transaction.exchangeDetail!.received,
      );
      state = AddEditExchangeState(
        fromCurrencyCode: transaction.money.currencyCode,
        toCurrencyCode: transaction.exchangeDetail!.received.currencyCode,
        date: transaction.date,
        note: transaction.note ?? '',
        triad: initialTriad,
      );
    } else {
      final from = ref.read(selectedCurrencyProvider);
      state = AddEditExchangeState(
        fromCurrencyCode: from,
        toCurrencyCode: _defaultCounterCurrency(from),
        date: DateTime.now(),
      );
    }
    _loadRecentExchanges();
  }

  Future<void> _loadRecentExchanges() async {
    try {
      final list = await ref
          .read(transactionRepositoryProvider)
          .getRecentExchanges(limit: 10);
      final editingId = _transaction?.id;
      final filtered = editingId == null
          ? list
          : list.where((tx) => tx.id != editingId).toList();
      if (ref.mounted) {
        state = state.copyWith(recentExchanges: filtered);
      }
    } catch (_) {
      // 無本地 DB（例如獨立 Widget 測試環境）時靜默維持空清單，不中斷介面。
    }
  }

  void updateInput(ExchangeInputField field, String rawValue) {
    final nextTriad = ExchangeTriadSolver.onFieldEdited(
      state.triad,
      field: field,
      rawText: rawValue,
      fromCurrency: state.fromCurrency,
      toCurrency: state.toCurrency,
    );
    state = state.copyWith(triad: nextTriad);
  }

  void applyReference(TransactionModel reference) {
    if (!reference.isExchange || reference.exchangeDetail == null) return;
    final nextFrom = CurrencyRegistry.of(reference.money.currencyCode);
    final nextTo =
        CurrencyRegistry.of(reference.exchangeDetail!.received.currencyCode);
    final nextTriad = ExchangeTriadSolver.onCurrenciesChanged(
      state.triad,
      fromCurrency: nextFrom,
      toCurrency: nextTo,
    );
    state = state.copyWith(
      fromCurrencyCode: nextFrom.code,
      toCurrencyCode: nextTo.code,
      triad: nextTriad,
    );
  }

  void updateNote(String note) {
    state = state.copyWith(note: note);
  }

  void updateFromCurrency(String code) {
    final normalized = CurrencyRegistry.of(code).code;
    final nextFromCode = normalized;
    final nextToCode = normalized == state.toCurrencyCode
        ? state.fromCurrencyCode
        : state.toCurrencyCode;
    final nextTriad = ExchangeTriadSolver.onCurrenciesChanged(
      state.triad,
      fromCurrency: CurrencyRegistry.of(nextFromCode),
      toCurrency: CurrencyRegistry.of(nextToCode),
    );
    state = state.copyWith(
      fromCurrencyCode: nextFromCode,
      toCurrencyCode: nextToCode,
      triad: nextTriad,
    );
  }

  void updateToCurrency(String code) {
    final normalized = CurrencyRegistry.of(code).code;
    final nextToCode = normalized;
    final nextFromCode = normalized == state.fromCurrencyCode
        ? state.toCurrencyCode
        : state.fromCurrencyCode;
    final nextTriad = ExchangeTriadSolver.onCurrenciesChanged(
      state.triad,
      fromCurrency: CurrencyRegistry.of(nextFromCode),
      toCurrency: CurrencyRegistry.of(nextToCode),
    );
    state = state.copyWith(
      fromCurrencyCode: nextFromCode,
      toCurrencyCode: nextToCode,
      triad: nextTriad,
    );
  }

  void swapCurrencies() {
    final nextFrom = state.toCurrency;
    final nextTo = state.fromCurrency;
    final nextTriad = ExchangeTriadSolver.onCurrenciesSwapped(
      state.triad,
      newFromCurrency: nextFrom,
      newToCurrency: nextTo,
    );
    state = state.copyWith(
      fromCurrencyCode: nextFrom.code,
      toCurrencyCode: nextTo.code,
      triad: nextTriad,
    );
  }

  void updateDate(DateTime date) {
    state = state.copyWith(date: date);
  }

  Future<bool> saveExchange({
    required String titleText,
    String? noteText,
  }) async {
    if (state.isSaving) return false;

    final spentMoney = MoneyInputParser.tryParse(
      state.triad.spentText,
      state.fromCurrencyCode,
    );
    if (spentMoney == null || !spentMoney.isPositive) {
      state = state.copyWith(error: '請輸入大於 0 的換出金額');
      return false;
    }

    final receivedMoney = MoneyInputParser.tryParse(
      state.triad.receivedText,
      state.toCurrencyCode,
    );
    if (receivedMoney == null || !receivedMoney.isPositive) {
      state = state.copyWith(error: '請輸入大於 0 的換入金額');
      return false;
    }

    if (spentMoney.currencyCode == receivedMoney.currencyCode) {
      state = state.copyWith(error: '換出與換入幣別不可相同');
      return false;
    }

    state = state.copyWith(isSaving: true, error: null);

    final trimmedTitle = titleText.trim();
    final trimmedNote = (noteText ?? state.note).trim();
    final newTx = TransactionModel.exchange(
      id: _transaction?.id,
      notionId: _transaction?.notionId,
      title: trimmedTitle.isNotEmpty ? trimmedTitle : null,
      spent: spentMoney,
      received: receivedMoney,
      accountId: _transaction?.accountId,
      date: state.date,
      createdAt: _transaction?.createdAt ?? DateTime.now(),
      note: trimmedNote.isNotEmpty ? trimmedNote : null,
      syncStatus: _transaction?.syncStatus ??
          TransactionModel.exchange(
            spent: spentMoney,
            received: receivedMoney,
            date: state.date,
          ).syncStatus,
      syncVersion: _transaction?.syncVersion ?? 0,
    );

    try {
      if (_transaction == null) {
        await ref.read(transactionListProvider.notifier).addTransaction(newTx);
      } else {
        await ref
            .read(transactionListProvider.notifier)
            .updateTransaction(newTx);
      }
      state = state.copyWith(isSaving: false);
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, error: e.toString());
      return false;
    }
  }

  Future<void> deleteExchange() async {
    if (_transaction?.id != null) {
      await ref
          .read(transactionListProvider.notifier)
          .deleteTransaction(_transaction!.id!, _transaction!.notionId);
    }
  }
}

final addEditExchangeControllerProvider =
    NotifierProvider<AddEditExchangeController, AddEditExchangeState>(
  AddEditExchangeController.new,
);
