import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class AddEditExchangeState {
  final String fromCurrencyCode;
  final String toCurrencyCode;
  final DateTime date;
  final String note;
  final bool inverseQuote;
  final bool isSaving;
  final List<TransactionModel> recentExchanges;
  final String? error;

  const AddEditExchangeState({
    required this.fromCurrencyCode,
    required this.toCurrencyCode,
    required this.date,
    this.note = '',
    this.inverseQuote = false,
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
    bool? inverseQuote,
    bool? isSaving,
    List<TransactionModel>? recentExchanges,
    String? error,
  }) {
    return AddEditExchangeState(
      fromCurrencyCode: fromCurrencyCode ?? this.fromCurrencyCode,
      toCurrencyCode: toCurrencyCode ?? this.toCurrencyCode,
      date: date ?? this.date,
      note: note ?? this.note,
      inverseQuote: inverseQuote ?? this.inverseQuote,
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
      state = AddEditExchangeState(
        fromCurrencyCode: transaction.money.currencyCode,
        toCurrencyCode: transaction.exchangeDetail!.received.currencyCode,
        date: transaction.date,
        note: transaction.note ?? '',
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

  void applyReference(TransactionModel reference) {
    if (!reference.isExchange || reference.exchangeDetail == null) return;
    state = state.copyWith(
      fromCurrencyCode: reference.money.currencyCode,
      toCurrencyCode: reference.exchangeDetail!.received.currencyCode,
    );
  }

  void updateNote(String note) {
    state = state.copyWith(note: note);
  }

  void updateFromCurrency(String code) {
    final normalized = CurrencyRegistry.of(code).code;
    if (normalized == state.toCurrencyCode) {
      state = state.copyWith(
        fromCurrencyCode: normalized,
        toCurrencyCode: state.fromCurrencyCode,
      );
    } else {
      state = state.copyWith(fromCurrencyCode: normalized);
    }
  }

  void updateToCurrency(String code) {
    final normalized = CurrencyRegistry.of(code).code;
    if (normalized == state.fromCurrencyCode) {
      state = state.copyWith(
        fromCurrencyCode: state.toCurrencyCode,
        toCurrencyCode: normalized,
      );
    } else {
      state = state.copyWith(toCurrencyCode: normalized);
    }
  }

  void swapCurrencies() {
    state = state.copyWith(
      fromCurrencyCode: state.toCurrencyCode,
      toCurrencyCode: state.fromCurrencyCode,
    );
  }

  void toggleQuoteDirection() {
    state = state.copyWith(inverseQuote: !state.inverseQuote);
  }

  void updateDate(DateTime date) {
    state = state.copyWith(date: date);
  }

  /// 依雙邊輸入文字即時計算純數值匯率字串；任一側未填或無效則回傳 `null`。
  String? computeLiveRate({
    required String spentText,
    required String receivedText,
  }) {
    final spent = MoneyInputParser.tryParse(spentText, state.fromCurrencyCode);
    final received =
        MoneyInputParser.tryParse(receivedText, state.toCurrencyCode);
    if (spent == null ||
        !spent.isPositive ||
        received == null ||
        !received.isPositive) {
      return null;
    }
    final rate = state.inverseQuote
        ? received.majorUnits / spent.majorUnits
        : spent.majorUnits / received.majorUnits;
    return rate.toStringAsFixed(4);
  }

  Future<bool> saveExchange({
    required String spentText,
    required String receivedText,
    required String titleText,
    String? noteText,
  }) async {
    if (state.isSaving) return false;

    final spentMoney =
        MoneyInputParser.tryParse(spentText, state.fromCurrencyCode);
    if (spentMoney == null || !spentMoney.isPositive) {
      state = state.copyWith(error: '請輸入大於 0 的換出金額');
      return false;
    }

    final receivedMoney =
        MoneyInputParser.tryParse(receivedText, state.toCurrencyCode);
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
