import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/payment_capture/application/payment_capture_bridge.dart';
import 'package:equity_tracker/features/payment_capture/data/payment_capture_repository.dart';
import 'package:equity_tracker/features/payment_capture/domain/services/capture_default_category_resolver.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class PaymentCaptureCoordinator {
  final Ref _ref;
  final PaymentCaptureRepository _repository;
  final PaymentCaptureBridge _bridge;
  bool _initialized = false;

  PaymentCaptureCoordinator(this._ref, this._repository, this._bridge);

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _repository.getRules();
    await _ensureDefaultCategoryMaterialized();

    _bridge.registerCallbacks(
      onTransactionCaptured: (_) async {
        _ref.invalidate(transactionListProvider);
        if (_ref.read(notionConfigControllerProvider).isEnabled) {
          _ref.read(notionSyncServiceProvider).schedulePush();
        }
      },
      onEditTransactionRequested: _navigateToEditScreen,
    );

    final initialEditTxId = await _bridge.consumeInitialEditTxId();
    if (initialEditTxId != null) {
      await _navigateToEditScreen(initialEditTxId);
    }
  }

  Future<void> _ensureDefaultCategoryMaterialized() async {
    final config = await _repository.loadConfig();
    final categories =
        await _ref.read(categoryRepositoryProvider).getCategories();
    final resolvedId = CaptureDefaultCategoryResolver.resolveDefaultCategoryId(
      categories,
      config.defaultCategoryId,
    );
    if (resolvedId != null && resolvedId != config.defaultCategoryId) {
      await _repository.setDefaultCategoryId(resolvedId);
    }
  }

  Future<void> _navigateToEditScreen(int txId) async {
    final tx =
        await _ref.read(transactionRepositoryProvider).getTransactionById(txId);
    if (tx == null) return;

    final route = tx.isExchange ? '/add-exchange' : '/add-transaction';
    _ref.read(goRouterProvider).push(route, extra: {'transaction': tx});
  }
}
