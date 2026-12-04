import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/notifications/services/system_notification_service.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class AppNotificationService {
  final SystemNotificationService _systemNotificationService;
  final CategoryRepository _categoryRepository;

  AppNotificationService(
    this._systemNotificationService,
    this._categoryRepository,
  );

  Future<void> showTransactionAddedNotification(
    TransactionModel transaction,
  ) async {
    final amountStr = CurrencyFormatter.format(transaction.money);

    String body;
    if (transaction.isExchange) {
      final receivedStr =
          CurrencyFormatter.format(transaction.exchangeDetail!.received);
      body = '已成功新增換匯：$amountStr → $receivedStr';
    } else {
      final typeStr = transaction.type.isIncome ? '收入' : '支出';
      var categoryName = '未分類';
      if (transaction.categoryId != null) {
        final category =
            await _categoryRepository.getCategoryById(transaction.categoryId!);
        if (category != null) {
          categoryName = category.name;
        }
      }
      body = '已成功新增一筆 [$categoryName] $typeStr $amountStr';
    }

    await _systemNotificationService.showNotification(
      id: transaction.id ?? transaction.hashCode,
      title: '自動記帳：${transaction.title ?? ''}',
      body: body,
      payload: transaction.id?.toString(),
    );
  }
}
