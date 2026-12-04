import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/features/auto_bookkeeping/data/auto_bookkeeping_repository.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/data_management/migration/legacy_v2_backup_migrator.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/settings/data/settings_repository.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';

class BackupRestoreResult {
  final int categoriesImported;
  final int transactionsImported;
  final int recurringTransactionsImported;
  const BackupRestoreResult(
    this.categoriesImported,
    this.transactionsImported,
    this.recurringTransactionsImported,
  );
}

enum SnapshotSource {
  importBackup,
  clearData,
}

class NativeBackupService {
  static const int currentBackupVersion = 3;

  final CategoryRepository _categoryRepo;
  final TransactionRepository _transactionRepo;
  final ISyncStateRepository _syncStateRepo;
  final AutoBookkeepingRepository? _autoBookkeepingRepo;
  final SettingsRepository? _settingsRepo;

  NativeBackupService(
    this._categoryRepo,
    this._transactionRepo,
    this._syncStateRepo, [
    this._autoBookkeepingRepo,
    this._settingsRepo,
  ]);

  Future<String> createBackupJson() async {
    final categories = await _categoryRepo.getCategories();
    final transactions = await _transactionRepo.getAllTransactions();
    final recurring = await _transactionRepo.getAllRecurringTransactions();

    final notionConfig = await _syncStateRepo.exportState();
    final autoBookkeepingConfig = await _autoBookkeepingRepo?.exportState();
    final primaryCurrency = await _settingsRepo?.getPrimaryCurrencyCode() ??
        CurrencyRegistry.defaultPrimaryCode;
    final enabledCurrencies = await _settingsRepo?.getEnabledCurrencyCodes() ??
        CurrencyRegistry.defaultEnabledCodes;

    final backupData = {
      'version': currentBackupVersion,
      'timestamp': DateTime.now().toIso8601String(),
      'currency_settings': {
        'primary_currency': primaryCurrency,
        'enabled_currencies': enabledCurrencies,
      },
      'categories': categories.map((c) => c.toMap()).toList(),
      'transactions': transactions.map((t) => t.toMap()).toList(),
      'recurring_transactions': recurring.map((r) => r.toMap()).toList(),
      'notion_config': notionConfig,
      if (autoBookkeepingConfig != null)
        'auto_bookkeeping_config': autoBookkeepingConfig,
    };

    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(backupData);
  }

  String _getSnapshotFileName(SnapshotSource source) {
    switch (source) {
      case SnapshotSource.importBackup:
        return 'snapshot_import_backup.json';
      case SnapshotSource.clearData:
        return 'snapshot_clear_data.json';
    }
  }

  Future<void> createSnapshot(SnapshotSource source) async {
    final jsonContent = await createBackupJson();
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/${_getSnapshotFileName(source)}');
    await file.writeAsString(jsonContent);
  }

  Future<bool> hasSnapshot(SnapshotSource source) async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/${_getSnapshotFileName(source)}');
    return await file.exists();
  }

  Future<BackupRestoreResult> restoreFromSnapshot(SnapshotSource source) async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/${_getSnapshotFileName(source)}');
    if (!await file.exists()) {
      throw Exception('No snapshot found for $source.');
    }
    final content = await file.readAsString();
    final result = await replaceDatabaseFromContent(content);
    await file.delete();
    return result;
  }

  Future<BackupRestoreResult> replaceDatabaseFromContent(
    String jsonContent,
  ) async {
    final dynamic json = jsonDecode(jsonContent);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Root must be object');
    }

    final backupVersion = (json['version'] as num?)?.toInt() ?? 2;
    final isLegacyV2 = backupVersion < currentBackupVersion;

    final List<dynamic> catList = json['categories'] ?? [];
    final List<dynamic> txnList = json['transactions'] ?? [];
    final List<dynamic> recurringList = json['recurring_transactions'] ?? [];

    await _transactionRepo.clearAllTransactions();
    await _transactionRepo.clearAllRecurringTransactions();
    await _categoryRepo.clearAllCategories();

    int categoriesImported = 0;
    int transactionsImported = 0;
    int recurringTransactionsImported = 0;

    for (final catMap in catList) {
      if (catMap is! Map<String, dynamic>) continue;
      try {
        final importedCat = CategoryModel.fromMap(catMap);
        await _categoryRepo.addCategoryModel(importedCat);
        categoriesImported++;
      } catch (_) {}
    }

    for (final txnMap in txnList) {
      if (txnMap is! Map<String, dynamic>) continue;
      try {
        final importedTxn = isLegacyV2
            ? LegacyV2BackupMigrator.migrateTransaction(txnMap)
            : TransactionModel.fromMap(txnMap);
        await _transactionRepo.insertTransaction(importedTxn);
        transactionsImported++;
      } catch (_) {}
    }

    for (final recMap in recurringList) {
      if (recMap is! Map<String, dynamic>) continue;
      try {
        final importedRec = isLegacyV2
            ? LegacyV2BackupMigrator.migrateRecurring(recMap)
            : RecurringTransactionModel.fromMap(recMap);
        await _transactionRepo.insertRecurringTransaction(importedRec);
        recurringTransactionsImported++;
      } catch (_) {}
    }

    // 還原幣別偏好（v3 以上）
    if (!isLegacyV2 && json['currency_settings'] is Map<String, dynamic>) {
      final cs = json['currency_settings'] as Map<String, dynamic>;
      final primary = cs['primary_currency'] as String?;
      final enabled = cs['enabled_currencies'] as List<dynamic>?;
      if (primary != null && CurrencyRegistry.isSupported(primary)) {
        await _settingsRepo?.setPrimaryCurrencyCode(primary);
      }
      if (enabled != null) {
        final validEnabled = enabled
            .whereType<String>()
            .where(CurrencyRegistry.isSupported)
            .toList();
        if (validEnabled.isNotEmpty) {
          await _settingsRepo?.setEnabledCurrencyCodes(validEnabled);
        }
      }
    } else if (isLegacyV2) {
      await _settingsRepo?.setPrimaryCurrencyCode(
        LegacyV2BackupMigrator.legacyDefaultCurrency,
      );
    }

    if (json.containsKey('notion_config') &&
        json['notion_config'] is Map<String, dynamic>) {
      await _syncStateRepo.importState(
        json['notion_config'] as Map<String, dynamic>,
      );
    } else {
      await _syncStateRepo.resetCursors();
      await _syncStateRepo.importState({'token': null, 'database_id': null});
    }

    if (json.containsKey('auto_bookkeeping_config') &&
        json['auto_bookkeeping_config'] is Map<String, dynamic>) {
      await _autoBookkeepingRepo?.importState(
        json['auto_bookkeeping_config'] as Map<String, dynamic>,
      );
    }

    return BackupRestoreResult(
      categoriesImported,
      transactionsImported,
      recurringTransactionsImported,
    );
  }
}
