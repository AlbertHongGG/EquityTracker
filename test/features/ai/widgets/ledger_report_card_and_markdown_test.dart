import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_markdown_text.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ledger_report_card.dart';

void main() {
  group('AiMarkdownText Widget Tests', () {
    testWidgets('正確渲染標題、粗體、行內碼、無序與有序清單及引用區塊', (tester) async {
      const sample = '''
### 消費分析
第一次喝春宅是在 **2025/11/30**。

> 重點提示：`NT\$60` 屬於常態消費。

- 首次金額：**NT\$60**
1. 累計共 **36 次**
''';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AiMarkdownText(content: sample, isDark: false),
          ),
        ),
      );

      expect(find.text('消費分析'), findsOneWidget);
      expect(find.textContaining('2025/11/30', findRichText: true), findsOneWidget);
      expect(find.textContaining('NT\$60', findRichText: true), findsWidgets);
      expect(find.text('1.'), findsOneWidget);
      expect(find.textContaining('36 次', findRichText: true), findsOneWidget);
    });
  });

  group('LedgerReportCard Widget Tests', () {
    testWidgets('雙焦點複合提問與單筆合併標籤正確渲染且零溢位', (tester) async {
      final tx = AITransactionSummary(
        id: 1,
        title: '春宅',
        money: Money(minorUnits: 60, currencyCode: 'TWD'),
        categoryId: 'drink',
        date: DateTime(2026, 7, 27),
      );

      final attachment = LedgerQueryResultAttachment(
        subjectLabel: '春宅',
        reportSubtitle: '歷史軌跡',
        badgeText: '共 1 筆',
        focusItems: const [
          LedgerFocusItem(
            label: '首次消費',
            value: '2026/07/27',
            caption: '距今 131 天 · NT\$60',
          ),
          LedgerFocusItem(
            label: '最近一次',
            value: '2026/07/27',
            caption: '距今 131 天 · NT\$60',
          ),
        ],
        secondaryStats: const [
          LedgerStatCell(label: '累計次數', value: '1 次'),
          LedgerStatCell(label: '累計金額', value: 'NT\$60'),
        ],
        monthlyTrend: const [
          LedgerMonthlyBar(monthLabel: '10月', count: 0, ratio: 0),
          LedgerMonthlyBar(monthLabel: '11月', count: 1, ratio: 1),
        ],
        keyRecordsTitle: '關鍵紀錄',
        keyRecords: [
          LedgerTaggedRecord(tags: const ['首次', '最近'], transaction: tx),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LedgerReportCard(data: attachment, isDark: false),
            ),
          ),
        ),
      );

      expect(find.text('春宅'), findsWidgets);
      expect(find.text('歷史軌跡'), findsOneWidget);
      expect(find.text('首次消費'), findsOneWidget);
      expect(find.text('最近一次'), findsOneWidget);
      expect(find.text('近 3 個月趨勢'), findsOneWidget);
      expect(find.text('關鍵紀錄'), findsOneWidget);
      expect(find.text('首次 · 最近'), findsOneWidget);
    });
  });
}
