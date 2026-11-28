import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';
import 'package:equity_tracker/features/transaction/providers/recurring_transaction_notifier.dart';

class AddEditRecurringTransactionState {
  final TransactionType type;
  final Frequency frequency;
  final DateTime nextDueDate;
  final int amount;
  final String title;
  final String note;
  final MerchantInfo merchantInfo;
  final String? categoryId;
  final bool isEnabled;
  final bool isSaving;
  final String? error;

  AddEditRecurringTransactionState({
    required this.type,
    required this.frequency,
    required this.nextDueDate,
    this.amount = 0,
    this.title = '',
    this.note = '',
    this.merchantInfo = const MerchantInfo.empty(),
    this.categoryId,
    this.isEnabled = true,
    this.isSaving = false,
    this.error,
  });

  bool get hasExtraDetails =>
      note.trim().isNotEmpty || merchantInfo.isNotEmpty;

  TransactionDetailsDraft get detailsDraft => TransactionDetailsDraft(
        note: note,
        merchantInfo: merchantInfo,
      );

  AddEditRecurringTransactionState copyWith({
    TransactionType? type,
    Frequency? frequency,
    DateTime? nextDueDate,
    int? amount,
    String? title,
    String? note,
    MerchantInfo? merchantInfo,
    String? categoryId,
    bool clearCategory = false,
    bool? isEnabled,
    bool? isSaving,
    String? error,
  }) {
    return AddEditRecurringTransactionState(
      type: type ?? this.type,
      frequency: frequency ?? this.frequency,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      amount: amount ?? this.amount,
      title: title ?? this.title,
      note: note ?? this.note,
      merchantInfo: merchantInfo ?? this.merchantInfo,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      isEnabled: isEnabled ?? this.isEnabled,
      isSaving: isSaving ?? this.isSaving,
      error: error,
    );
  }
}

class AddEditRecurringTransactionController
    extends Notifier<AddEditRecurringTransactionState> {
  RecurringTransactionModel? _transaction;

  @override
  AddEditRecurringTransactionState build() {
    return AddEditRecurringTransactionState(
      type: TransactionType.expense,
      frequency: Frequency.monthly,
      nextDueDate: DateTime.now(),
    );
  }

  void init(RecurringTransactionModel? transaction) {
    _transaction = transaction;
    if (transaction != null) {
      state = AddEditRecurringTransactionState(
        type: transaction.type,
        frequency: transaction.frequency,
        nextDueDate: transaction.nextDueDate,
        amount: transaction.amount,
        title: transaction.title,
        note: transaction.note,
        merchantInfo: transaction.merchantInfo,
        categoryId: transaction.categoryId,
        isEnabled: transaction.isEnabled,
      );
    } else {
      state = AddEditRecurringTransactionState(
        type: TransactionType.expense,
        frequency: Frequency.monthly,
        nextDueDate: DateTime.now(),
      );
    }
  }

  void updateType(TransactionType type) {
    state = state.copyWith(type: type, clearCategory: true);
  }

  void updateFrequency(Frequency frequency) {
    state = state.copyWith(frequency: frequency);
  }

  void updateNextDueDate(DateTime nextDueDate) {
    state = state.copyWith(nextDueDate: nextDueDate);
  }

  void updateCategory(String categoryId) {
    state = state.copyWith(categoryId: categoryId);
  }

  void toggleEnabled() {
    state = state.copyWith(isEnabled: !state.isEnabled);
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

    final parsed = int.tryParse(amountText);
    if (parsed == null) {
      state = state.copyWith(error: 'Invalid Amount');
      return false;
    }
    if (parsed <= 0) {
      state = state.copyWith(error: 'Amount must be > 0');
      return false;
    }
    if (state.categoryId == null) {
      state = state.copyWith(error: 'Please select a category');
      return false;
    }

    state = state.copyWith(isSaving: true, error: null);

    final trimmedTitle = titleText.trim();
    final finalTitle = trimmedTitle.isEmpty ? state.frequency.label : trimmedTitle;

    final newTx = RecurringTransactionModel(
      id: _transaction?.id,
      title: finalTitle,
      amount: parsed,
      type: state.type,
      categoryId: state.categoryId!,
      frequency: state.frequency,
      nextDueDate: state.nextDueDate,
      lastGeneratedDate: _transaction?.lastGeneratedDate,
      isEnabled: state.isEnabled,
      note: state.note.trim(),
      merchantInfo: state.merchantInfo.normalized,
      createdAt: _transaction?.createdAt ?? DateTime.now(),
    );

    try {
      final notifier = ref.read(recurringTransactionListProvider.notifier);
      if (_transaction == null) {
        await notifier.addRecurringTransaction(newTx);
      } else {
        await notifier.updateRecurringTransaction(newTx);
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
          .read(recurringTransactionListProvider.notifier)
          .deleteRecurringTransaction(_transaction!.id!);
    }
  }
}

final addEditRecurringTransactionControllerProvider = NotifierProvider<
    AddEditRecurringTransactionController, AddEditRecurringTransactionState>(
  AddEditRecurringTransactionController.new,
);
