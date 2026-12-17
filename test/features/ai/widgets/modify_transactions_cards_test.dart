import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/application/workflows/modify_transactions/modify_transactions_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/action_prompt_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/attachment_result_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/clarification_status_pill.dart';

TransactionModificationProposal _makeProposal(int id) {
  return TransactionModificationProposal(
    transactionId: id,
    before: AITransactionSummary(
      id: id,
      title: '玉山銀行 #$id',
      money: Money(minorUnits: 280, currencyCode: 'TWD'),
      categoryId: 'cat_cc',
      date: DateTime(2026, 12, 10),
    ),
    beforeCategoryName: '信用卡',
    afterCategoryName: '交通',
    update: AITransactionUpdate(
      transactionId: id,
      title: '高鐵 #$id',
      categoryId: 'cat_traffic',
    ),
    changedFields: const {
      ModificationField.title,
      ModificationField.category,
    },
  );
}

void main() {
  testWidgets('ModificationConfirmationSpec 支援 Diff 預覽、展開收合與確認/取消按鈕回傳', (
    tester,
  ) async {
    WorkflowActionSelection? selectedAction;
    final proposals = List.generate(7, (i) => _makeProposal(i + 1));

    final state = ModificationConfirmationState(
      originalRequest: '修改信用卡為高鐵',
      criteria: const TransactionQueryCriteria(categoryIds: ['cat_cc']),
      editSpec: const UniformModificationSpec(
        changes: ModificationFieldChanges(title: '高鐵'),
      ),
      scopeLabel: '「信用卡」分類、金額 \$280',
      lockedProposals: proposals,
      categories: const [
        AICategoryRef(id: 'cat_cc', name: '信用卡', isExpense: true),
        AICategoryRef(id: 'cat_traffic', name: '交通', isExpense: true),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ActionPromptCards(
              suspendedState: state,
              isDark: false,
              onActionSelected: (action) => selectedAction = action,
            ),
          ),
        ),
      ),
    );

    expect(find.text('確認修改以下帳務紀錄'), findsOneWidget);
    expect(find.text('共 7 筆'), findsOneWidget);
    expect(find.text('高鐵 #1'), findsOneWidget);
    expect(find.text('高鐵 #7'), findsNothing); // 預設僅顯示 5 筆
    expect(find.text('展開其餘 2 筆'), findsOneWidget);

    await tester.tap(find.text('展開其餘 2 筆'));
    await tester.pumpAndSettle();
    expect(find.text('高鐵 #7'), findsOneWidget);

    await tester.ensureVisible(find.text('確認修改'));
    await tester.tap(find.text('確認修改'));
    expect(
      selectedAction,
      const WorkflowActionSelection.silent(
        ModificationConfirmationState.confirmActionPayload,
      ),
    );

    await tester.ensureVisible(find.text('取消'));
    await tester.tap(find.text('取消'));
    expect(
      selectedAction,
      const WorkflowActionSelection.silent(
        ModificationConfirmationState.cancelActionPayload,
      ),
    );
  });

  testWidgets('ModifiedTransactionsAttachment 透過 AttachmentResultCards 正確渲染並轉發點擊交易 ID',
      (tester) async {
    int? tappedTransactionId;
    final payload = ModifiedTransactionsAttachment([_makeProposal(42)]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttachmentResultCards(
            payload: payload,
            isDark: false,
            onTransactionTap: (id) => tappedTransactionId = id,
          ),
        ),
      ),
    );

    expect(find.text('帳務修改明細'), findsOneWidget);
    expect(find.text('共 1 筆'), findsOneWidget);
    expect(find.text('高鐵 #42'), findsOneWidget);
    expect(find.text('交通'), findsOneWidget);

    await tester.tap(find.text('高鐵 #42'));
    expect(tappedTransactionId, 42);
  });

  testWidgets('TextClarificationSpec 不再重複渲染橘色文字卡片（僅由上方 AI 氣泡呈現）',
      (tester) async {
    const state = ModificationClarificationState(
      originalRequest: '修改信用卡',
      clarificationHistory: [],
      question: '請說明要改成什麼內容。',
      attemptCount: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActionPromptCards(
            suspendedState: state,
            isDark: false,
            onActionSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('請說明要改成什麼內容。'), findsNothing);
    expect(find.byType(SizedBox), findsOneWidget);
  });

  testWidgets('ClarificationStatusPill 正確渲染浮動膠囊並透過關閉圖示觸發取消',
      (tester) async {
    var cancelled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClarificationStatusPill(
            label: '補充回覆中',
            isDark: false,
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );

    expect(find.text('補充回覆中'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(cancelled, isTrue);
  });
}
