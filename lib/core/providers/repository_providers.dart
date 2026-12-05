import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/settings/data/settings_repository.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_api_client.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/notion_sync/data/sync_state_repository_impl.dart';
import 'package:equity_tracker/features/payment_capture/data/payment_capture_repository.dart';

import 'package:equity_tracker/core/logging/providers/logging_providers.dart';

final notionApiClientProvider = Provider<NotionApiClient>((ref) {
  final client = NotionApiClient(ref.watch(apiCallRecorderProvider));
  ref.onDispose(client.close);
  return client;
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository();
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository();
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(sharedPreferencesProvider));
});

final syncStateRepositoryProvider = Provider<ISyncStateRepository>((ref) {
  return SyncStateRepositoryImpl();
});

final paymentCaptureRepositoryProvider = Provider<PaymentCaptureRepository>((ref) {
  return PaymentCaptureRepository(ref.watch(sharedPreferencesProvider));
});
