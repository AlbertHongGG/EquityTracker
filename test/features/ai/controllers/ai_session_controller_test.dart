import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/application/orchestrator/ai_orchestrator.dart';
import 'package:equity_tracker/features/ai/di/ai_providers.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_connection_error.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_parsing_error.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/intent_router_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_session_controller.dart';

class _FakeAIProvider implements AIProvider {
  @override
  String get name => 'fake';

  @override
  String get model => 'fake-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: '{}');

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    yield GenerateResponse(text: '{}');
  }
}

class _StubSuspendedState extends WorkflowSuspendedState {
  const _StubSuspendedState() : super(intent: AIIntent.deleteTransactions);

  @override
  WorkflowInteractionSpec get interactionSpec =>
      const TextClarificationSpec();
}

class _ControllableOrchestrator extends AIOrchestrator {
  int handleCallCount = 0;
  Completer<WorkflowStepResult>? pendingCompleter;
  bool shouldThrow = false;
  Object? errorToThrow;
  WorkflowStepResult nextResult = const WorkflowCompleted(message: 'done');

  _ControllableOrchestrator()
      : super(
          intentRouter: IntentRouterAgent(_FakeAIProvider()),
          workflows: const [],
        );

  @override
  Future<WorkflowStepResult> handleInput(
    String input, {
    WorkflowSuspendedState? suspendedState,
    void Function(String step)? onProgress,
  }) async {
    handleCallCount++;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    if (shouldThrow) {
      throw Exception('network timeout');
    }
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    return nextResult;
  }
}

void main() {
  group('AISessionController Tests', () {
    test('處理中時重複呼叫 sendMessage 應被鎖定防止併發重入', () async {
      final orchestrator = _ControllableOrchestrator();
      final completer = Completer<WorkflowStepResult>();
      orchestrator.pendingCompleter = completer;

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);

      final firstCall = controller.sendMessage('第一次輸入');
      // 尚未完成時立刻送出第二次
      await controller.sendMessage('重複連點輸入');

      expect(orchestrator.handleCallCount, 1);

      completer.complete(const WorkflowCompleted(message: '完成'));
      await firstCall;

      final state = container.read(aiSessionControllerProvider);
      expect(state.isProcessing, isFalse);
      expect(state.messages.where((m) => m.type == ChatMessageType.user).length, 1);
    });

    test('發生暫態例外時應保留先前的 suspendedState，不遺失使用者多輪進度', () async {
      final orchestrator = _ControllableOrchestrator();
      const suspended = _StubSuspendedState();
      orchestrator.nextResult = const WorkflowRequiresInput(suspended);

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);
      await controller.sendMessage('刪除帳目');
      expect(container.read(aiSessionControllerProvider).suspendedState, suspended);

      // 下一輪因網路異常失敗
      orchestrator.shouldThrow = true;
      await controller.sendMessage('改成昨天');

      final state = container.read(aiSessionControllerProvider);
      expect(state.isProcessing, isFalse);
      expect(state.suspendedState, suspended);
      expect(state.messages.last.type, ChatMessageType.error);
    });

    test('cancelActiveWorkflow 應釋放掛起狀態並記錄系統取消訊息', () async {
      final orchestrator = _ControllableOrchestrator();
      orchestrator.nextResult = const WorkflowRequiresInput(_StubSuspendedState());

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);
      await controller.sendMessage('刪除帳目');
      expect(container.read(aiSessionControllerProvider).suspendedState, isNotNull);

      controller.cancelActiveWorkflow();

      final state = container.read(aiSessionControllerProvider);
      expect(state.suspendedState, isNull);
      expect(state.messages.last.type, ChatMessageType.system);
      expect(state.messages.last.text, contains('已取消'));
    });

    test('攜帶結果附件時維持單一 AI 回合訊息並保留附件', () async {
      final orchestrator = _ControllableOrchestrator();
      orchestrator.nextResult = const WorkflowCompleted(
        message: '第一次喝春宅是在 **2025/11/30**。',
        payload: LedgerQueryResultAttachment(
          subjectLabel: '春宅',
          badgeText: '很少消費',
          summaryStats: [
            LedgerStatCell(label: '累計次數', value: '2 次'),
          ],
          monthlyTrend: [],
          anchorRecords: [],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);
      await controller.sendMessage('第一次喝春宅是什麼時候？');

      final aiMessages = container
          .read(aiSessionControllerProvider)
          .messages
          .where((m) => m.type == ChatMessageType.ai)
          .toList();
      expect(aiMessages.length, 1);
      expect(aiMessages.single.text, contains('2025/11/30'));
      expect(aiMessages.single.payload, isA<LedgerQueryResultAttachment>());
    });

    test('submitAction(silent) 應靜默送出協定 payload，絕不產生使用者對話氣泡', () async {
      final orchestrator = _ControllableOrchestrator();
      orchestrator.nextResult = const WorkflowCompleted(
        message: '已取消本次帳務修改，未變更任何紀錄。',
      );

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);
      await controller.submitAction(
        const WorkflowActionSelection.silent('__CANCEL_MODIFY_TRANSACTIONS__'),
      );

      final state = container.read(aiSessionControllerProvider);
      expect(state.messages.where((m) => m.type == ChatMessageType.user), isEmpty);
      expect(state.messages, hasLength(1));
      expect(state.messages.single.type, ChatMessageType.ai);
      expect(state.messages.single.text, '已取消本次帳務修改，未變更任何紀錄。');
    });

    test('submitAction(echo) 應正常顯示自然語言選項回顯氣泡', () async {
      final orchestrator = _ControllableOrchestrator();
      orchestrator.nextResult = const WorkflowCompleted(message: '已完成。');

      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);
      await controller.submitAction(
        const WorkflowActionSelection.echo('50嵐'),
      );

      final state = container.read(aiSessionControllerProvider);
      final userMessages =
          state.messages.where((m) => m.type == ChatMessageType.user).toList();
      expect(userMessages, hasLength(1));
      expect(userMessages.single.text, '50嵐');
    });

    test('發生 AIConnectionError 與 AIParsingError 時呈現精簡可讀錯誤訊息，絕不偽裝成澄清狀態', () async {
      final orchestrator = _ControllableOrchestrator();
      final container = ProviderContainer(
        overrides: [
          aiOrchestratorProvider.overrideWithValue(orchestrator),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiSessionControllerProvider.notifier);

      orchestrator.errorToThrow = AIConnectionError('GeminiFlow', '429 rate limit');
      await controller.sendMessage('修改帳務');
      var state = container.read(aiSessionControllerProvider);
      expect(state.suspendedState, isNull);
      expect(state.messages.last.type, ChatMessageType.error);
      expect(state.messages.last.text, 'AI 服務連線異常，請稍後再試。');

      orchestrator.errorToThrow = AIParsingError('ModificationPlan', 'bad json');
      await controller.sendMessage('修改帳務');
      state = container.read(aiSessionControllerProvider);
      expect(state.suspendedState, isNull);
      expect(state.messages.last.type, ChatMessageType.error);
      expect(state.messages.last.text, 'AI 回應格式異常，請重新傳送一次。');
    });
  });
}
