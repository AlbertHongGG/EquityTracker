import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_page_dto.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_transaction_mapper.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

void main() {
  const categories = [
    CategoryModel(
      id: 'cat_cc',
      name: '信用卡',
      iconCodePoint: 0,
      colorValue: 0xFF000000,
      type: TransactionType.expense,
    ),
    CategoryModel(
      id: 'cat_other',
      name: '其他',
      iconCodePoint: 0,
      colorValue: 0xFF000000,
      type: TransactionType.expense,
    ),
  ];

  group('NotionTransactionMapper', () {
    test('serializes and deserializes expense with note bidirectionally', () {
      final tx = TransactionModel.expense(
        notionId: 'page_1',
        title: '玉山銀行刷卡',
        money: Money(minorUnits: 675, currencyCode: 'TWD'),
        categoryId: 'cat_cc',
        date: DateTime(2026, 12, 4, 14, 30),
        note: '信用卡消費675元通知',
      );

      final props = NotionTransactionMapper.toNotionProperties(tx, '信用卡');
      expect(props[NotionSchema.title]['title'][0]['text']['content'], '玉山銀行刷卡');
      expect(props[NotionSchema.type]['select']['name'], 'expense');
      expect(props[NotionSchema.currency]['select']['name'], 'TWD');
      expect(props[NotionSchema.amount]['number'], 675);
      expect(props[NotionSchema.category]['select']['name'], '信用卡');
      expect(props[NotionSchema.note]['rich_text'][0]['text']['content'], '信用卡消費675元通知');

      // Simulate Notion API response where rich_text spans carry plain_text.
      final responseProps = Map<String, dynamic>.from(props);
      responseProps[NotionSchema.title] = {
        'title': [
          {'plain_text': '玉山銀行刷卡'},
        ],
      };
      responseProps[NotionSchema.note] = {
        'rich_text': [
          {'plain_text': '信用卡消費675元通知'},
        ],
      };

      final parsed = NotionTransactionMapper.toTransactionModel(
        NotionPageDto(id: 'page_1', properties: responseProps),
        categories,
      );

      expect(parsed.notionId, 'page_1');
      expect(parsed.title, '玉山銀行刷卡');
      expect(parsed.money, Money(minorUnits: 675, currencyCode: 'TWD'));
      expect(parsed.categoryId, 'cat_cc');
      expect(parsed.note, '信用卡消費675元通知');
    });

    test('serializes and deserializes exchange with counter fields and note', () {
      final tx = TransactionModel.exchange(
        notionId: 'page_2',
        title: 'TWD -> JPY',
        spent: Money(minorUnits: 10000, currencyCode: 'TWD'),
        received: Money(minorUnits: 45000, currencyCode: 'JPY'),
        date: DateTime(2026, 12, 5, 10, 0),
        note: '臨櫃換匯',
      );

      final props = NotionTransactionMapper.toNotionProperties(tx, null);
      expect(props[NotionSchema.type]['select']['name'], 'exchange');
      expect(props[NotionSchema.counterCurrency]['select']['name'], 'JPY');
      expect(props[NotionSchema.counterAmount]['number'], 45000);
      expect(
        props[NotionSchema.category]['select']['name'],
        NotionSchema.exchangeCategoryName,
      );
      expect(props[NotionSchema.note]['rich_text'][0]['text']['content'], '臨櫃換匯');
    });
  });
}
