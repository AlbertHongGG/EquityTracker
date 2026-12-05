import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/application/workflows/ledger_query/ledger_query_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_analytics_engine.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_match_grouper.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_query_plan_validator.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_models.dart';

class LedgerQueryWorkflow implements IAIWorkflow {
  static const int _maxDisambiguationGroups = 25;

  final ILedgerGateway ledgerGateway;
  final LedgerQueryPlannerAgent plannerAgent;
  final LedgerDisambiguationAgent disambiguationAgent;
  final LedgerAnswerAgent answerAgent;
  final LedgerQueryPlanValidator planValidator;
  final LedgerMatchGrouper matchGrouper;
  final LedgerAnalyticsEngine analyticsEngine;
  final DateTime Function() _now;

  LedgerQueryWorkflow({
    required this.ledgerGateway,
    required this.plannerAgent,
    required this.disambiguationAgent,
    required this.answerAgent,
    this.planValidator = const LedgerQueryPlanValidator(),
    this.matchGrouper = const LedgerMatchGrouper(),
    LedgerAnalyticsEngine? analyticsEngine,
    DateTime Function()? nowProvider,
  })  : _now = nowProvider ?? DateTime.now,
        analyticsEngine = analyticsEngine ??
            LedgerAnalyticsEngine(nowProvider: nowProvider ?? DateTime.now);

  @override
  WorkflowDescriptor get descriptor => const WorkflowDescriptor(
        intent: AIIntent.queryLedger,
        displayName: '帳本消費問答與頻率分析',
        description:
            '使用者詢問過去消費紀錄、第一次或最後一次買某東西的時間、消費頻率、次數或花費統計（非記帳、非刪除）。',
        examples: [
          '我最後一次吃麥當勞是什麼時候？',
          '我第一次買星巴克是什麼時候？',
          '我最近喝紅茶的頻率高嗎？一個月幾次？',
          '這個月餐飲總共花了多少錢？',
        ],
      );

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) {
    return _runQuery(userInput, onProgress: onProgress);
  }

  @override
  Future<WorkflowStepResult> resume(
    String userReply,
    WorkflowSuspendedState suspendedState, {
    void Function(String step)? onProgress,
  }) async {
    if (suspendedState is! LedgerQuerySuspendedState) {
      return const WorkflowFailed('無效的帳本問答工作流狀態');
    }

    switch (suspendedState) {
      case LedgerQueryClarificationState():
        return _runQuery(userReply, onProgress: onProgress);

      case LedgerQueryDisambiguationState():
        final trimmed = userReply.trim();

        // 1. 確定性選項晶片點擊：直接取出預先綁定的 groupIds 過濾，零 LLM 延遲
        for (final option in suspendedState.options) {
          if (option.label == trimmed) {
            final filteredTxs = _filterTransactionsByGroupIds(
              transactions: suspendedState.matchedTransactions,
              groups: suspendedState.groups,
              selectedGroupIds: option.groupIds,
            );
            final updatedPlan = suspendedState.plan.copyWith(
              subjectLabel: option.label,
            );
            return _analyzeAndAnswer(
              originalUserQuery: suspendedState.originalUserQuery,
              plan: updatedPlan,
              transactions: filteredTxs,
              onProgress: onProgress,
            );
          }
        }

        // 2. 使用者改用文字補充：委派 DisambiguationAgent 解析篩選或重規劃
        onProgress?.call('正在依據您的補充條件篩選紀錄...');
        final replyDecision = await disambiguationAgent.resolveReply(
          LedgerDisambiguationReplyInput(
            originalUserQuery: suspendedState.originalUserQuery,
            userReply: trimmed,
            candidateGroups:
                suspendedState.groups.take(_maxDisambiguationGroups).toList(),
          ),
        );

        switch (replyDecision) {
          case DisambiguationProceed(:final selectedGroupIds):
            final filteredTxs = _filterTransactionsByGroupIds(
              transactions: suspendedState.matchedTransactions,
              groups: suspendedState.groups,
              selectedGroupIds: selectedGroupIds,
            );
            return _analyzeAndAnswer(
              originalUserQuery: suspendedState.originalUserQuery,
              plan: suspendedState.plan,
              transactions: filteredTxs,
              onProgress: onProgress,
            );

          case DisambiguationReplan(:final revisedQuery):
            return _runQuery(revisedQuery, onProgress: onProgress);

          case DisambiguationNeedsSelection():
            return _runQuery(trimmed, onProgress: onProgress);
        }
    }
  }

  Future<WorkflowStepResult> _runQuery(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call('正在解析您的查詢問題...');
    final categories = await ledgerGateway.getActiveCategories();

    final planResult = await plannerAgent.execute(
      LedgerQueryPlanInput(
        userInput: userInput,
        currentDate: _now(),
        categories: categories,
      ),
    );

    switch (planResult) {
      case LedgerQueryNeedsClarification(:final question):
        return WorkflowRequiresInput(
          LedgerQueryClarificationState(question: question),
          promptMessage: question,
        );

      case LedgerQueryPlanned(:final plan):
        final validation = planValidator.validate(
          plan,
          validCategories: categories,
        );

        switch (validation) {
          case LedgerQueryPlanInvalid(:final reason):
            return WorkflowRequiresInput(
              LedgerQueryClarificationState(question: reason),
              promptMessage: reason,
            );

          case LedgerQueryPlanValid(plan: final validPlan):
            onProgress?.call('正在檢索相關消費紀錄...');
            final matched = await ledgerGateway.queryTransactionsForAnalysis(
              validPlan,
            );

            // 零結果短路：省去 LLM 呼叫，直接誠實回報查無資料
            if (matched.isEmpty) {
              return WorkflowCompleted(
                message: _buildZeroResultMessage(validPlan),
              );
            }

            final groups = matchGrouper.group(matched, categories: categories);

            // 條件式查後消歧義閘門：僅在「關鍵字查詢 且 命中 >= 2 組品項」時觸發
            if (matchGrouper.shouldDisambiguate(validPlan, groups)) {
              onProgress?.call('正在確認命中項目是否需要進一步聚焦...');
              final candidateGroups =
                  groups.take(_maxDisambiguationGroups).toList();
              final decision = await disambiguationAgent.execute(
                LedgerDisambiguationInput(
                  originalUserQuery: userInput,
                  subjectLabel: validPlan.subjectLabel,
                  candidateGroups: candidateGroups,
                ),
              );

              switch (decision) {
                case DisambiguationNeedsSelection(
                    :final question,
                    :final options,
                  ):
                  return WorkflowRequiresInput(
                    LedgerQueryDisambiguationState(
                      originalUserQuery: userInput,
                      question: question,
                      plan: validPlan,
                      matchedTransactions: matched,
                      groups: groups,
                      options: options,
                    ),
                  );

                case DisambiguationProceed(:final selectedGroupIds):
                  final filtered = _filterTransactionsByGroupIds(
                    transactions: matched,
                    groups: candidateGroups,
                    selectedGroupIds: selectedGroupIds,
                  );
                  return _analyzeAndAnswer(
                    originalUserQuery: userInput,
                    plan: validPlan,
                    transactions: filtered.isEmpty ? matched : filtered,
                    onProgress: onProgress,
                  );

                case DisambiguationReplan(:final revisedQuery):
                  return _runQuery(revisedQuery, onProgress: onProgress);
              }
            }

            return _analyzeAndAnswer(
              originalUserQuery: userInput,
              plan: validPlan,
              transactions: matched,
              onProgress: onProgress,
            );
        }
    }
  }

  Future<WorkflowStepResult> _analyzeAndAnswer({
    required String originalUserQuery,
    required LedgerQueryPlan plan,
    required List<AITransactionSummary> transactions,
    void Function(String step)? onProgress,
  }) async {
    if (transactions.isEmpty) {
      return WorkflowCompleted(message: _buildZeroResultMessage(plan));
    }

    onProgress?.call('正在統計消費數據並整理回答...');
    final report = analyticsEngine.analyze(
      plan: plan,
      transactions: transactions,
    );

    final answerText = await answerAgent.execute(
      LedgerAnswerInput(
        originalUserQuery: originalUserQuery,
        report: report,
      ),
    );

    return WorkflowCompleted(
      message: answerText,
      payload: LedgerQueryResultAttachment(
        subjectLabel: report.subjectLabel,
        metrics: _buildSummaryMetrics(report),
        sampleTransactions: report.evidenceSamples,
      ),
    );
  }

  List<AITransactionSummary> _filterTransactionsByGroupIds({
    required List<AITransactionSummary> transactions,
    required List<LedgerMatchGroup> groups,
    required List<String> selectedGroupIds,
  }) {
    final selectedSet = selectedGroupIds.toSet();
    final allowedTxIds = <int>{};
    for (final group in groups) {
      if (selectedSet.contains(group.groupId)) {
        allowedTxIds.addAll(group.transactionIds);
      }
    }
    return transactions
        .where((tx) => allowedTxIds.contains(tx.id))
        .toList(growable: false);
  }

  List<LedgerQueryMetricItem> _buildSummaryMetrics(
    LedgerAnalyticsReport report,
  ) {
    String fmtDate(DateTime dt) =>
        '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';

    final metrics = <LedgerQueryMetricItem>[
      LedgerQueryMetricItem(label: '總次數', value: '${report.totalCount} 次'),
      LedgerQueryMetricItem(
        label: '近 30 天',
        value: '${report.frequency.countLast30Days} 次',
      ),
    ];

    if (report.lastTransaction != null) {
      metrics.add(
        LedgerQueryMetricItem(
          label: '最近一次',
          value: fmtDate(report.lastTransaction!.date),
        ),
      );
    }

    if (report.currencyStats.isNotEmpty) {
      final totalText = report.currencyStats
          .map((s) => CurrencyFormatter.format(s.total))
          .join('、');
      metrics.add(LedgerQueryMetricItem(label: '累計金額', value: totalText));
    }

    return metrics;
  }

  String _buildZeroResultMessage(LedgerQueryPlan plan) {
    final target = plan.keyword ?? plan.subjectLabel;
    if (plan.startDate != null || plan.endDate != null) {
      return '在指定時間範圍內，查無與「$target」相關的消費紀錄。';
    }
    return '目前帳本中查無與「$target」相關的消費紀錄。';
  }
}
