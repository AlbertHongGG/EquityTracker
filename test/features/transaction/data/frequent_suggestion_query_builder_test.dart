import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/frequent_suggestion_query_builder.dart';
import 'package:equity_tracker/features/transaction/domain/frequent_suggestion.dart';

void main() {
  const builder = FrequentSuggestionQueryBuilder();

  group('FrequentSuggestionQueryBuilder & Domain Model Tests', () {
    test('空查詢時以 COUNT(DISTINCT SUBSTR(date, 1, 10)) 計天數並排除 pendingDelete 與 exchange', () {
      final spec = builder.build(
        SuggestionQuery(field: SuggestionField.title, query: '   ', limit: 10),
      );

      expect(spec.sql, contains('COUNT(DISTINCT SUBSTR(date, 1, 10)) AS activeDays'));
      expect(spec.sql, contains('MAX(date) AS lastUsedDate'));
      expect(spec.sql, contains('syncStatus != ?'));
      expect(spec.sql, contains('type != ?'));
      expect(spec.sql, contains('GROUP BY TRIM(title)'));
      expect(
        spec.sql,
        contains('ORDER BY activeDays DESC, lastUsedDate DESC, value ASC'),
      );
      expect(spec.sql, isNot(contains('LIKE')));
      expect(
        spec.args,
        [SyncStatus.pendingDelete.name, TransactionType.exchange.name, 10],
      );
    });

    test('帶關鍵字查詢時正確轉義 LIKE 萬用字元（%、_、\\）', () {
      final spec = builder.build(
        SuggestionQuery(
          field: SuggestionField.merchantName,
          query: r'50%_嵐\店',
          limit: 5,
        ),
      );

      expect(spec.sql, contains('TRIM(merchantName) AS value'));
      expect(spec.sql, contains("TRIM(merchantName) LIKE ? ESCAPE '\\'"));
      expect(spec.args, [
        SyncStatus.pendingDelete.name,
        TransactionType.exchange.name,
        r'%50\%\_嵐\\店%',
        5,
      ]);
    });

    test('支援所有白名單欄位（title、merchantName、note）', () {
      for (final field in SuggestionField.values) {
        final spec = builder.build(SuggestionQuery(field: field));
        expect(spec.sql, contains('TRIM(${field.columnName}) AS value'));
        expect(spec.sql, contains('GROUP BY TRIM(${field.columnName})'));
      }
    });

    test('SuggestionQuery 自動正規化前後空白以維持 Riverpod family 快取一致性', () {
      final q1 = SuggestionQuery(field: SuggestionField.title, query: ' 7-11 ');
      final q2 = SuggestionQuery(field: SuggestionField.title, query: '7-11');
      final q3 = SuggestionQuery(field: SuggestionField.note, query: '7-11');

      expect(q1, equals(q2));
      expect(q1.hashCode, equals(q2.hashCode));
      expect(q1, isNot(equals(q3)));
    });

    test('FrequentSuggestion.fromRow 正確反序列化聚合結果', () {
      final item = FrequentSuggestion.fromRow({
        'value': ' 7-ELEVEN 大龍門市 ',
        'activeDays': 12,
        'lastUsedDate': '2026-11-28T14:30:00.000',
      });

      expect(item.value, '7-ELEVEN 大龍門市');
      expect(item.activeDays, 12);
      expect(item.lastUsedDate, DateTime(2026, 11, 28, 14, 30));
    });
  });
}
