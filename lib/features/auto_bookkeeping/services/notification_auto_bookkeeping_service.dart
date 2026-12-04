import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/auto_bookkeeping/data/auto_bookkeeping_repository.dart';
import 'package:equity_tracker/features/auto_bookkeeping/domain/models/raw_notification_data.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class NotificationAutoBookkeepingService {
  static const MethodChannel _channel =
      MethodChannel('com.jasonhong.equitytracker/notification_listener');

  final Ref _ref;
  final AutoBookkeepingRepository _repository;
  bool _isInitialized = false;

  NotificationAutoBookkeepingService(this._ref, this._repository);

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    await _repository.getRules();
    _channel.setMethodCallHandler(_handleNativeCall);
    await checkInitialEditRequest();
  }

  Future<bool> isPermissionGranted() async {
    try {
      final bool? res = await _channel.invokeMethod<bool>('isPermissionGranted');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openPermissionSettings() async {
    try {
      await _channel.invokeMethod('openPermissionSettings');
    } catch (_) {}
  }

  Future<void> checkInitialEditRequest() async {
    try {
      final dynamic txId = await _channel.invokeMethod('getInitialEditTxId');
      if (txId != null && txId is num && txId > 0) {
        await _navigateToEditScreen(txId.toInt());
      }
    } catch (_) {}
  }

  Future<bool> simulateNotification(RawNotificationData raw) async {
    try {
      final bool? result =
          await _channel.invokeMethod<bool>('simulateNotification', raw.toMap());
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onTransactionAdded':
        _ref.invalidate(transactionListProvider);
        final notionConfig = _ref.read(notionConfigControllerProvider);
        if (notionConfig.isEnabled) {
          _ref.read(notionSyncServiceProvider).schedulePush();
        }
        break;

      case 'onEditTransactionRequested':
        final args = call.arguments;
        if (args is Map && args['id'] != null) {
          final txId = (args['id'] as num).toInt();
          await _navigateToEditScreen(txId);
        }
        break;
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
