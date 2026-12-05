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
    testWidgets('統一消費檔案卡完整呈現摘要列、月趨勢與合併標籤錨點', (tester) async {
      final tx = AITransactionSummary(
        id: 1,
        title: '臺北市大同運動中心',
        money: Money(minorUnits: 50, currencyCode: 'TWD'),
        categoryId: 'fitness',
        date: DateTime(2026, 9, 15),
      );

      final attachment = LedgerQueryResultAttachment(
        subjectLabel: '健身',
        badgeText: '偶爾消費',
        summaryStats: const [
          LedgerStatCell(label: '累計次數', value: '4 次'),
          LedgerStatCell(label: '近 30 天', value: '0 次'),
          LedgerStatCell(label: '累計金額', value: 'NT\$200'),
          LedgerStatCell(label: '平均單筆', value: 'NT\$50'),
        ],
        monthlyTrend: const [
          LedgerMonthlyBar(monthLabel: '10月', count: 2, ratio: 1.0),
          LedgerMonthlyBar(monthLabel: '11月', count: 0, ratio: 0.0),
          LedgerMonthlyBar(monthLabel: '12月', count: 0, ratio: 0.0),
        ],
        anchorRecords: [
          LedgerTaggedRecord(
            tags: const ['首次', '最近'],
            relativeTimeLabel: '81 天前',
            transaction: tx,
          ),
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

      expect(find.text('健身'), findsOneWidget);
      expect(find.text('偶爾消費'), findsOneWidget);
      expect(find.text('累計次數'), findsOneWidget);
      expect(find.text('近 30 天'), findsOneWidget);
      expect(find.text('累計金額'), findsOneWidget);
      expect(find.text('平均單筆'), findsOneWidget);
      expect(find.text('近 3 個月趨勢'), findsOneWidget);
      expect(find.text('關鍵紀錄'), findsOneWidget);
      expect(find.text('首次 · 最近'), findsOneWidget);
      expect(find.textContaining('81 天前'), findsOneWidget);
    });
  });
}
