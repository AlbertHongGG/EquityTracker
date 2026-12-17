import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/widgets/month_selector_title.dart';
import 'package:equity_tracker/features/app/widgets/main_bottom_nav.dart';
import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/action_prompt_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/attachment_result_cards.dart';

void main() {
  group('MonthSelectorTitle', () {
    testWidgets('formats selected date as yyyy/MM', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonthSelectorTitle(
              selectedDate: DateTime(2026, 11, 1),
              onPrevious: () {},
              onNext: () {},
            ),
          ),
        ),
      );

      expect(find.text('2026/11'), findsOneWidget);
      expect(find.text('26 / 11'), findsNothing);
    });
  });

  group('CustomBottomNavBar', () {
    testWidgets('uses index 3 for Settings tab instead of AI button',
        (tester) async {
      int? tappedIndex;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CustomBottomNavBar(
                selectedIndex: 0,
                onItemTapped: (i) => tappedIndex = i,
              ),
            ),
          ),
        ),
      );

      final gearFinder = find.byWidgetPredicate(
        (w) => w is FaIcon && w.icon?.codePoint == FontAwesomeIcons.gear.codePoint,
      );
      final robotFinder = find.byWidgetPredicate(
        (w) => w is FaIcon && w.icon?.codePoint == FontAwesomeIcons.robot.codePoint,
      );
      expect(gearFinder, findsOneWidget);
      expect(robotFinder, findsNothing);

      await tester.tap(gearFinder);
      await tester.pump();
      expect(tappedIndex, 3);
    });
  });

  group('AI Delete Cards Redesign', () {
    testWidgets(
        'ActionPromptCards renders clean title, scope pill, button hierarchy, and no verbose footer hint',
        (tester) async {
      WorkflowActionSelection? selectedAction;
      final state = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          keyword: '超商',
        ),
        rangeLabel: '2026/11/01 ~ 2026/11/30 的包含「超商」',
        matchedTransactions: [
          AITransactionSummary(
            id: 1,
            title: '統一超商',
            money: Money(minorUnits: 6, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 11),
          ),
          AITransactionSummary(
            id: 2,
            title: '統一超商',
            money: Money(minorUnits: 6, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 11),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActionPromptCards(
              suspendedState: state,
              isDark: false,
              onActionSelected: (action) => selectedAction = action,
            ),
          ),
        ),
      );

      expect(find.text('確認刪除項目'), findsOneWidget);
      expect(find.text('2 筆 · NT\$12'), findsOneWidget);
      expect(find.text('2026/11/01 ~ 2026/11/30 的包含「超商」'), findsOneWidget);
      expect(find.textContaining('點擊上方按鈕即可執行'), findsNothing);
      expect(find.byType(TextButton), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pump();
      expect(
        selectedAction,
        const WorkflowActionSelection.silent(
          DeleteConfirmationActions.cancelPayload,
        ),
      );

      await tester.tap(find.text('確認刪除'));
      await tester.pump();
      expect(
        selectedAction,
        const WorkflowActionSelection.silent(
          DeleteConfirmationActions.confirmPayload,
        ),
      );
    });

    testWidgets(
        'AttachmentResultCards renders concise deleted summary header without duplicated range label',
        (tester) async {
      final payload = DeletedTransactionsAttachment(
        items: [
          AITransactionSummary(
            id: 1,
            title: '統一超商',
            money: Money(minorUnits: 6, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 11),
          ),
          AITransactionSummary(
            id: 2,
            title: '統一超商',
            money: Money(minorUnits: 6, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 11),
          ),
        ],
        totalAmountSummary: 'NT\$12',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttachmentResultCards(
              payload: payload,
              isDark: false,
            ),
          ),
        ),
      );

      expect(find.text('已刪除明細'), findsOneWidget);
      expect(find.text('總計 NT\$12'), findsOneWidget);
      expect(find.text('統一超商'), findsNWidgets(2));
    });

    testWidgets(
        'ActionPromptCards 確認刪除超過 5 筆時支援展開全部項目與收合',
        (tester) async {
      final txs = [
        for (var i = 1; i <= 7; i++)
          AITransactionSummary(
            id: i,
            title: '待刪消費 $i',
            money: Money(minorUnits: 50, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, i),
          ),
      ];
      final suspended = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 7),
        ),
        rangeLabel: '2026/11/01 - 2026/11/07',
        matchedTransactions: txs,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActionPromptCards(
                suspendedState: suspended,
                isDark: false,
                onActionSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('待刪消費 5'), findsOneWidget);
      expect(find.text('待刪消費 6'), findsNothing);
      expect(find.text('展開其餘 2 筆'), findsOneWidget);

      await tester.tap(find.text('展開其餘 2 筆'));
      await tester.pump();

      expect(find.text('待刪消費 7'), findsOneWidget);
      expect(find.text('收合明細'), findsOneWidget);

      await tester.tap(find.text('收合明細'));
      await tester.pump();

      expect(find.text('待刪消費 6'), findsNothing);
    });

    testWidgets('刪除確認卡與已刪除卡於去重模式下正確顯示備註副標與去重標籤', (tester) async {
      final item = AITransactionSummary(
        id: 201,
        title: '全聯福利中心 新竹金山',
        note: '可可好朋友 x1',
        money: Money(minorUnits: 75, currencyCode: 'TWD'),
        categoryId: 'cat_food',
        date: DateTime(2026, 12, 15),
      );
      final suspended = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 12, 15),
          endDate: DateTime(2026, 12, 15, 23, 59, 59),
          keyword: '全聯',
        ),
        rangeLabel: '2026/12/15 的包含「全聯」',
        matchedTransactions: [item],
        selectionMode: DeleteSelectionMode.duplicatesOnly,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ActionPromptCards(
                  suspendedState: suspended,
                  isDark: false,
                  onActionSelected: (_) {},
                ),
                AttachmentResultCards(
                  payload: DeletedTransactionsAttachment(
                    items: [item],
                    totalAmountSummary: 'NT\$75',
                  ),
                  isDark: false,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('2026/12/15 的包含「全聯」 · 僅重複副本'), findsOneWidget);
      expect(find.text('可可好朋友 x1'), findsNWidgets(2));
    });
  });
}
