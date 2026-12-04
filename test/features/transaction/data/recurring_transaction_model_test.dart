import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/domain/process_recurring_transactions_usecase.dart';

class _FakeTransactionRepository extends TransactionRepository {
  final List<RecurringTransactionModel> enabledRules;
  final List<TransactionModel> insertedTransactions = [];
  final List<RecurringTransactionModel> updatedRules = [];
  int _nextId = 1;

  _FakeTransactionRepository(this.enabledRules);

  @override
  Future<List<RecurringTransactionModel>> getEnabledRecurringTransactions() async {
    return enabledRules;
  }

  @override
  Future<List<TransactionModel>> batchInsertTransactions(
    List<TransactionModel> transactions, {
    required bool isNotionSyncEnabled,
  }) async {
    final status =
        isNotionSyncEnabled ? SyncStatus.pendingCreate : SyncStatus.synced;
    final inserted = transactions
        .map((tx) => tx.copyWith(id: _nextId++, syncStatus: status))
        .toList();
    insertedTransactions.addAll(inserted);
    return inserted;
  }

  @override
  Future<int> updateRecurringTransaction(
    RecurringTransactionModel transaction,
  ) async {
    updatedRules.add(transaction);
    return 1;
  }
}

void main() {
  group('RecurringTransactionModel with Multi-Currency & MerchantInfo', () {
    test('round-trips currency, amountMinor, note and merchantInfo', () {
      final due = DateTime(2026, 11, 1, 9, 0);
      final created = DateTime(2026, 10, 1, 9, 0);

      final model = RecurringTransactionModel(
        id: 10,
        title: 'Netflix',
        type: TransactionType.expense,
        money: Money(minorUnits: 999, currencyCode: 'USD'),
        categoryId: 'cat-ent',
        frequency: Frequency.monthly,
        nextDueDate: due,
        createdAt: created,
        note: '家庭方案',
        merchantInfo: const MerchantInfo(
          name: 'Netflix Inc.',
          taxId: '28479522',
          address: 'Los Gatos',
        ),
      );

      final map = model.toMap();
      expect(map['currencyCode'], 'USD');
      expect(map['amountMinor'], 999);
      expect(map['note'], '家庭方案');

      final restored = RecurringTransactionModel.fromMap(map);
      expect(restored.money, Money(minorUnits: 999, currencyCode: 'USD'));
      expect(restored.merchantInfo, model.merchantInfo);
    });
  });

  group('ProcessRecurringTransactionsUseCase', () {
    test('propagates currency, note and normalized merchantInfo', () async {
      final pastDue = DateTime.now().subtract(const Duration(minutes: 5));
      final rule = RecurringTransactionModel(
        id: 1,
        title: '電信費',
        type: TransactionType.expense,
        money: Money(minorUnits: 499, currencyCode: 'TWD'),
        categoryId: 'cat-life',
        frequency: Frequency.monthly,
        nextDueDate: pastDue,
        createdAt: pastDue,
        note: '  自動扣款門號  ',
        merchantInfo: const MerchantInfo(
          name: '  中華電信股份有限公司  ',
          taxId: '96979933',
          address: '台北市中正區信義路一段21之3號',
        ),
      );

      final repo = _FakeTransactionRepository([rule]);
      final useCase = ProcessRecurringTransactionsUseCase(repo);

      final generated = await useCase.execute(isNotionSyncEnabled: true);

      expect(generated, hasLength(1));
      final tx = generated.first;
      expect(tx.title, '電信費');
      expect(tx.money, Money(minorUnits: 499, currencyCode: 'TWD'));
      expect(tx.note, '自動扣款門號');
      expect(tx.merchantInfo.name, '中華電信股份有限公司');
      expect(tx.syncStatus, SyncStatus.pendingCreate);
      expect(repo.updatedRules, hasLength(1));
    });

    test('sets note to null and synced status when Notion sync is disabled',
        () async {
      final pastDue = DateTime.now().subtract(const Duration(minutes: 5));
      final rule = RecurringTransactionModel(
        id: 2,
        title: '訂閱費',
        type: TransactionType.expense,
        money: Money(minorUnits: 199, currencyCode: 'TWD'),
        categoryId: 'cat-life',
        frequency: Frequency.monthly,
        nextDueDate: pastDue,
        createdAt: pastDue,
        note: '   ',
      );

      final repo = _FakeTransactionRepository([rule]);
      final useCase = ProcessRecurringTransactionsUseCase(repo);

      final generated = await useCase.execute(isNotionSyncEnabled: false);

      expect(generated, hasLength(1));
      expect(generated.first.note, isNull);
      expect(generated.first.syncStatus, SyncStatus.synced);
    });
  });
}
