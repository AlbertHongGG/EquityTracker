import 'package:flutter_test/flutter_test.dart';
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
      RecurringTransactionModel transaction) async {
    updatedRules.add(transaction);
    return 1;
  }
}

void main() {
  group('RecurringTransactionModel with MerchantInfo', () {
    test('round-trips note and merchantInfo through toMap and fromMap', () {
      final due = DateTime(2026, 11, 1, 9, 0);
      final created = DateTime(2026, 10, 1, 9, 0);

      final model = RecurringTransactionModel(
        id: 10,
        title: '月租停車費',
        type: TransactionType.expense,
        amount: 3500,
        categoryId: 'cat-transport',
        frequency: Frequency.monthly,
        nextDueDate: due,
        createdAt: created,
        note: 'B2 車位 18 號',
        merchantInfo: const MerchantInfo(
          name: '京站實業股份有限公司',
          taxId: '28479522',
          address: '台北市大同區承德路一段1號',
        ),
      );

      final map = model.toMap();
      expect(map['note'], 'B2 車位 18 號');
      expect(map['merchantName'], '京站實業股份有限公司');
      expect(map['taxId'], '28479522');
      expect(map['address'], '台北市大同區承德路一段1號');

      final restored = RecurringTransactionModel.fromMap(map);
      expect(restored.note, 'B2 車位 18 號');
      expect(restored.merchantInfo, model.merchantInfo);

      final cleared = restored.copyWith(
        note: '',
        merchantInfo: const MerchantInfo.empty(),
      );
      expect(cleared.merchantInfo.isEmpty, isTrue);
      expect(cleared.toMap()['merchantName'], isNull);
    });
  });

  group('ProcessRecurringTransactionsUseCase', () {
    test('propagates note and normalized merchantInfo to generated transactions',
        () async {
      final pastDue = DateTime.now().subtract(const Duration(minutes: 5));
      final rule = RecurringTransactionModel(
        id: 1,
        title: '電信費',
        type: TransactionType.expense,
        amount: 499,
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
      expect(tx.note, '自動扣款門號');
      expect(tx.merchantInfo.name, '中華電信股份有限公司');
      expect(tx.merchantInfo.taxId, '96979933');
      expect(tx.merchantInfo.address, '台北市中正區信義路一段21之3號');
      expect(tx.syncStatus, SyncStatus.pendingCreate);
      expect(repo.updatedRules, hasLength(1));
    });

    test('sets note to null and synced status when Notion sync is disabled', () async {
      final pastDue = DateTime.now().subtract(const Duration(minutes: 5));
      final rule = RecurringTransactionModel(
        id: 2,
        title: '訂閱費',
        type: TransactionType.expense,
        amount: 199,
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
      expect(generated.first.merchantInfo.isEmpty, isTrue);
      expect(generated.first.syncStatus, SyncStatus.synced);
    });
  });
}
