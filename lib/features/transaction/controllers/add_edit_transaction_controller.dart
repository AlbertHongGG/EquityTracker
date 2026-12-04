import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class AddEditTransactionState {
  final TransactionType type;
  final String currencyCode;
  final DateTime date;
  final String title;
  final String note;
  final MerchantInfo merchantInfo;
  final String? categoryId;
  final bool isSaving;
  final String? error;

  AddEditTransactionState({
    required this.type,
    required this.currencyCode,
    required this.date,
    this.title = '',
    this.note = '',
    this.merchantInfo = const MerchantInfo.empty(),
    this.categoryId,
    this.isSaving = false,
    this.error,
  });

  bool get hasExtraDetails =>
      note.trim().isNotEmpty || merchantInfo.isNotEmpty;

  TransactionDetailsDraft get detailsDraft => TransactionDetailsDraft(
        note: note,
        merchantInfo: merchantInfo,
      );

  AddEditTransactionState copyWith({
    TransactionType? type,
    String? currencyCode,
    DateTime? date,
    String? title,
    String? note,
    MerchantInfo? merchantInfo,
    String? categoryId,
    bool clearCategory = false,
    bool? isSaving,
    String? error,
  }) {
    return AddEditTransactionState(
      type: type ?? this.type,
      currencyCode: currencyCode ?? this.currencyCode,
      date: date ?? this.date,
      title: title ?? this.title,
      note: note ?? this.note,
      merchantInfo: merchantInfo ?? this.merchantInfo,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      isSaving: isSaving ?? this.isSaving,
      error: error,
    );
  }
}

class AddEditTransactionController extends Notifier<AddEditTransactionState> {
  TransactionModel? _transaction;

  @override
  AddEditTransactionState build() {
    return AddEditTransactionState(
      type: TransactionType.expense,
      currencyCode: CurrencyRegistry.defaultPrimaryCode,
      date: DateTime.now(),
    );
  }

  void init(TransactionModel? transaction, DateTime? initialDate) {
    _transaction = transaction;
    if (transaction != null) {
      state = AddEditTransactionState(
        type: transaction.type,
        currencyCode: transaction.money.currencyCode,
        date: transaction.date,
        title: transaction.title ?? '',
        note: transaction.note ?? '',
        merchantInfo: transaction.merchantInfo,
        categoryId: transaction.categoryId,
      );
      return;
    }

    final defaultCurrency = ref.read(selectedCurrencyProvider);
    final now = DateTime.now();
    final date = initialDate != null
        ? DateTime(
            initialDate.year,
            initialDate.month,
            initialDate.day,
            now.hour,
            now.minute,
            now.second,
          )
        : now;

    state = AddEditTransactionState(
      type: TransactionType.expense,
      currencyCode: defaultCurrency,
      date: date,
    );
  }

  void updateType(TransactionType type) {
    if (type.isExchange) return;
    state = state.copyWith(type: type, clearCategory: true);
  }

  void updateCurrency(String currencyCode) {
    state = state.copyWith(
      currencyCode: CurrencyRegistry.of(currencyCode).code,
      error: null,
    );
  }

  void updateDate(DateTime date) {
    state = state.copyWith(date: date);
  }

  void updateCategory(String categoryId) {
    state = state.copyWith(categoryId: categoryId);
  }

  void updateExtraDetails(TransactionDetailsDraft draft) {
    final normalized = draft.normalized;
    state = state.copyWith(
      note: normalized.note,
      merchantInfo: normalized.merchantInfo,
    );
  }

  Future<bool> saveTransaction({
    required String titleText,
    required String amountText,
  }) async {
    if (state.isSaving) return false;

    final parsedMoney =
        MoneyInputParser.tryParse(amountText, state.currencyCode);
    if (parsedMoney == null || !parsedMoney.isPositive) {
      state = state.copyWith(error: 'Amount must be > 0');
      return false;
    }
    if (state.categoryId == null) {
      state = state.copyWith(error: 'Please select a category');
      return false;
    }

    state = state.copyWith(isSaving: true, error: null);

    final trimmedNote = state.note.trim();
    final newTx = state.type == TransactionType.income
        ? TransactionModel.income(
            id: _transaction?.id,
            notionId: _transaction?.notionId,
            title: titleText.isNotEmpty ? titleText : null,
            money: parsedMoney,
            categoryId: state.categoryId!,
            date: state.date,
            createdAt: _transaction?.createdAt ?? DateTime.now(),
            note: trimmedNote.isNotEmpty ? trimmedNote : null,
            merchantInfo: state.merchantInfo.normalized,
            syncStatus: _transaction?.syncStatus ??
                TransactionModel.income(
                  money: parsedMoney,
                  categoryId: state.categoryId!,
                  date: state.date,
                ).syncStatus,
            syncVersion: _transaction?.syncVersion ?? 0,
          )
        : TransactionModel.expense(
            id: _transaction?.id,
            notionId: _transaction?.notionId,
            title: titleText.isNotEmpty ? titleText : null,
            money: parsedMoney,
            categoryId: state.categoryId!,
            date: state.date,
            createdAt: _transaction?.createdAt ?? DateTime.now(),
            note: trimmedNote.isNotEmpty ? trimmedNote : null,
            merchantInfo: state.merchantInfo.normalized,
            syncStatus: _transaction?.syncStatus ??
                TransactionModel.expense(
                  money: parsedMoney,
                  categoryId: state.categoryId!,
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

  Future<void> deleteTransaction() async {
    if (_transaction?.id != null) {
      await ref
          .read(transactionListProvider.notifier)
          .deleteTransaction(_transaction!.id!, _transaction!.notionId);
    }
  }
}

final addEditTransactionControllerProvider =
    NotifierProvider<AddEditTransactionController, AddEditTransactionState>(
  AddEditTransactionController.new,
);
