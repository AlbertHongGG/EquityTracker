import 'package:flutter/services.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/simulated_notification.dart';

class PaymentCaptureBridge {
  static const MethodChannel _channel =
      MethodChannel('com.jasonhong.equitytracker/payment_capture');

  void registerCallbacks({
    required Future<void> Function(int txId) onTransactionCaptured,
    required Future<void> Function(int txId) onEditTransactionRequested,
  }) {
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (args is! Map || args['id'] is! num) return;
      final txId = (args['id'] as num).toInt();

      switch (call.method) {
        case 'onTransactionAdded':
          await onTransactionCaptured(txId);
          break;
        case 'onEditTransactionRequested':
          await onEditTransactionRequested(txId);
          break;
      }
    });
  }

  Future<bool> isPermissionGranted() async {
    try {
      final res = await _channel.invokeMethod<bool>('isPermissionGranted');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openPermissionSettings');
    } catch (_) {}
  }

  Future<int?> consumeInitialEditTxId() async {
    try {
      final txId = await _channel.invokeMethod<dynamic>('getInitialEditTxId');
      if (txId is num && txId > 0) {
        return txId.toInt();
      }
    } catch (_) {}
    return null;
  }

  Future<bool> simulateNotification(SimulatedNotification notification) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'simulateNotification',
        notification.toMap(),
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}
