import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/transaction/controllers/transaction_list_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class _ThrowingTransactionRepository extends TransactionRepository {
  @override
  Future<List<TransactionModel>> getTransactionsByMonth(
    DateTime month, {
    String? currencyCode,
  }) async {
    throw ArgumentError('Corrupted row in SQLite');
  }

  @override
  Future<CurrencyTotalSummary> getCurrencyTotalSummary(
    String currencyCode,
  ) async {
    return CurrencyTotalSummary.zero(currencyCode);
  }
}

void main() {
  test('上游讀取發生例外時正確暴露 errorMessage，不靜默偽裝為空清單', () async {
    final container = ProviderContainer(
      overrides: [
        transactionRepositoryProvider
            .overrideWithValue(_ThrowingTransactionRepository()),
      ],
    );
    addTearDown(container.dispose);

    // 觸發 transactionListProvider 失敗
    await expectLater(
      container.read(transactionListProvider.future),
      throwsArgumentError,
    );

    final state = await container.read(transactionListControllerProvider.future);
    expect(state.errorMessage, isNotNull);
    expect(state.errorMessage, contains('Corrupted row in SQLite'));
    expect(state.groupedTransactions, isEmpty);
  });
}
