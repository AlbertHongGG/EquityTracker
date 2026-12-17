import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/services/duplicate_transaction_detector.dart';

void main() {
  const detector = DuplicateTransactionDetector();

  AITransactionSummary tx({
    required int id,
    required String title,
    String? note,
    required int minor,
    String currency = 'TWD',
    DateTime? date,
  }) {
    return AITransactionSummary(
      id: id,
      title: title,
      note: note,
      money: Money(minorUnits: minor, currencyCode: currency),
      categoryId: 'cat_food',
      date: date ?? DateTime(2026, 12, 15, 14, 0),
    );
  }

  group('DuplicateTransactionDetector', () {
    test('全聯 8 筆（4 組同日同價同品項重複）：每組保留最小 id，僅刪 4 筆較新副本', () {
      final items = [
        // 模擬查詢結果依時間降冪（較新 id 在前）
        tx(id: 202, title: '全聯福利中心 新竹金山', note: '可可好朋友 x1', minor: 75),
        tx(id: 204, title: '全聯福利中心 新竹金山', note: '獅王洗手柑橘 x1', minor: 99),
        tx(id: 206, title: '全聯福利中心 新竹金山', note: '紫菜蘇打餅乾 x2', minor: 60),
        tx(id: 208, title: '全聯福利中心 新竹金山', note: 'ARIEL 洗衣精', minor: 129),
        tx(id: 101, title: '全聯福利中心 新竹金山', note: '可可好朋友 x1', minor: 75),
        tx(id: 103, title: '全聯福利中心 新竹金山', note: '獅王洗手柑橘 x1', minor: 99),
        tx(id: 105, title: '全聯福利中心 新竹金山', note: '紫菜蘇打餅乾 x2', minor: 60),
        tx(id: 107, title: '全聯福利中心 新竹金山', note: 'ARIEL 洗衣精', minor: 129),
      ];

      final result = detector.detect(items);
      expect(result.hasDuplicates, isTrue);
      expect(result.duplicateGroupCount, 4);
      expect(result.keptOriginals.map((e) => e.id).toSet(), {101, 103, 105, 107});
      expect(
        result.duplicatesToDelete.map((e) => e.id).toList(),
        [202, 204, 206, 208],
      );
    });

    test('同日同店同金額但不同備註品項絕不誤判為重複', () {
      final items = [
        tx(id: 1, title: '全聯福利中心', note: '紫菜蘇打餅乾', minor: 60),
        tx(id: 2, title: '全聯福利中心', note: '科學麵家庭包', minor: 60),
      ];

      final result = detector.detect(items);
      expect(result.hasDuplicates, isFalse);
      expect(result.duplicatesToDelete, isEmpty);
    });

    test('三筆重複僅保留最早 1 筆並刪除 2 筆，且無視大小寫與多餘空白與同日時分秒差異', () {
      final items = [
        tx(
          id: 30,
          title: '  7-eleven  關東門市 ',
          note: '美式咖啡',
          minor: 45,
          date: DateTime(2026, 12, 15, 20, 30),
        ),
        tx(
          id: 10,
          title: '7-ELEVEN 關東門市',
          note: ' 美式咖啡 ',
          minor: 45,
          date: DateTime(2026, 12, 15, 8, 10),
        ),
        tx(
          id: 20,
          title: '7-ELEVEN 關東門市',
          note: '美式咖啡',
          minor: 45,
          date: DateTime(2026, 12, 15, 12, 00),
        ),
      ];

      final result = detector.detect(items);
      expect(result.duplicateGroupCount, 1);
      expect(result.keptOriginals.map((e) => e.id).toList(), [10]);
      expect(result.duplicatesToDelete.map((e) => e.id).toList(), [30, 20]);
    });

    test('跨日或不同幣別的相同交易不視為重複', () {
      final items = [
        tx(id: 1, title: '星巴克', minor: 150, date: DateTime(2026, 12, 14)),
        tx(id: 2, title: '星巴克', minor: 150, date: DateTime(2026, 12, 15)),
        tx(
          id: 3,
          title: '星巴克',
          minor: 150,
          currency: 'JPY',
          date: DateTime(2026, 12, 15),
        ),
      ];

      final result = detector.detect(items);
      expect(result.hasDuplicates, isFalse);
    });
  });
}
