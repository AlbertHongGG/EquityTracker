import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/data_management/migration/legacy_v2_backup_migrator.dart';

void main() {
  group('LegacyV2BackupMigrator', () {
    test('detects legacy v2 and migrates transaction & recurring to TWD losslessly', () {
      final v2Json = <String, dynamic>{
        'version': 2,
        'timestamp': '2026-12-04T10:00:00.000',
      };
      expect(LegacyV2BackupMigrator.isLegacyV2(v2Json), isTrue);
      expect(LegacyV2BackupMigrator.isLegacyV2({'version': 3}), isFalse);

      final migratedTx = LegacyV2BackupMigrator.migrateTransaction({
        'id': 1,
        'notionId': 'notion-1',
        'title': '牛肉麵',
        'type': 'expense',
        'amount': 180,
        'categoryId': 'cat_food',
        'date': '2026-12-01T12:00:00.000',
        'createdAt': '2026-12-01T12:00:00.000',
        'note': '加麵',
        'merchantName': '老王牛肉麵',
        'taxId': null,
        'address': null,
        'syncStatus': 'synced',
        'syncVersion': 2,
      });
      expect(migratedTx.money, Money(minorUnits: 180, currencyCode: 'TWD'));
      expect(migratedTx.title, '牛肉麵');
      expect(migratedTx.syncVersion, 2);

      final migratedRec = LegacyV2BackupMigrator.migrateRecurring({
        'id': 5,
        'title': '房租',
        'type': 'expense',
        'amount': 15000,
        'categoryId': 'cat_food',
        'frequency': 'monthly',
        'nextDueDate': '2027-01-01T09:00:00.000',
        'lastGeneratedDate': null,
        'isEnabled': 1,
        'note': '',
        'createdAt': '2026-01-01T09:00:00.000',
      });
      expect(migratedRec.money, Money(minorUnits: 15000, currencyCode: 'TWD'));
      expect(migratedRec.title, '房租');
    });
  });
}
