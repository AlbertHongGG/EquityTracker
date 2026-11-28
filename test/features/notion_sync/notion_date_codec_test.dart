import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';

void main() {
  group('NotionDateCodec', () {
    test('formatLocalDateTime 輸出包含明確時區偏移且還原後代表同一時間點', () {
      final localDt = DateTime(2026, 11, 11, 16, 35, 12, 345);
      final formatted = NotionDateCodec.formatLocalDateTime(localDt);

      // 必須符合 YYYY-MM-DDTHH:mm:ss.SSS[+-]HH:MM
      expect(
        formatted,
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}[+-]\d{2}:\d{2}$')),
      );

      final reparsed = NotionDateCodec.parseNotionDateToLocal(formatted);
      expect(reparsed, equals(localDt));
    });

    test('formatUtcCursor 輸出標準 UTC ISO-8601（結尾含 Z）', () {
      final localDt = DateTime(2026, 11, 11, 22, 10, 0);
      final cursor = NotionDateCodec.formatUtcCursor(localDt);

      expect(cursor.endsWith('Z'), isTrue);
      expect(DateTime.parse(cursor).toLocal(), equals(localDt));
    });

    test('parseNotionDateToLocal 能正確解析帶 +08:00 與 Z 的日期字串', () {
      final fromOffset =
          NotionDateCodec.parseNotionDateToLocal('2026-11-11T16:35:00.000+08:00');
      final fromUtc =
          NotionDateCodec.parseNotionDateToLocal('2026-11-11T08:35:00.000Z');

      expect(fromOffset.isUtc, isFalse);
      expect(fromUtc.isUtc, isFalse);
      expect(fromOffset.millisecondsSinceEpoch,
          equals(fromUtc.millisecondsSinceEpoch));
    });
  });
}
