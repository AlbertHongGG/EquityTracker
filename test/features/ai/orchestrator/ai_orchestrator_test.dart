import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/application/orchestrator/ai_orchestrator.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/intent_router_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class FakeAIProvider implements AIProvider {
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

class FakeIntentRouterAgent extends IntentRouterAgent {
  AIIntent mockedIntent = AIIntent.addTransaction;
  IntentRouterInput? lastInput;

  FakeIntentRouterAgent() : super(FakeAIProvider());

  @override
  Future<IntentRouterResult> execute(
    IntentRouterInput input, {
    void Function(String)? onChunk,
  }) async {
    lastInput = input;
    return IntentRouterResult(
      intent: mockedIntent,
      explanation: 'mock',
    );
  }
}

class StubWorkflow implements IAIWorkflow {
  @override
  final WorkflowDescriptor descriptor;
  bool startCalled = false;
  bool resumeCalled = false;

  StubWorkflow({
    required AIIntent intent,
    required String displayName,
    String example = '範例指令',
  }) : descriptor = WorkflowDescriptor(
          intent: intent,
          displayName: displayName,
          description: '$displayName 說明',
          examples: [example],
        );

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    startCalled = true;
    return const WorkflowCompleted(message: 'start ok');
  }

  @override
  Future<WorkflowStepResult> resume(
    String userReply,
    WorkflowSuspendedState suspendedState, {
    void Function(String step)? onProgress,
  }) async {
    resumeCalled = true;
    return const WorkflowCompleted(message: 'resume ok');
  }
}

class StubSuspendedState extends WorkflowSuspendedState {
  const StubSuspendedState(AIIntent intent) : super(intent: intent);

  @override
  WorkflowInteractionSpec get interactionSpec =>
      const TextClarificationSpec();
}

void main() {
  group('AIOrchestrator Tests', () {
    late FakeIntentRouterAgent fakeRouter;
    late StubWorkflow bookkeepingWf;
    late StubWorkflow reclassifyWf;
    late StubWorkflow deleteWf;
    late AIOrchestrator orchestrator;

    setUp(() {
      fakeRouter = FakeIntentRouterAgent();
      bookkeepingWf = StubWorkflow(
        intent: AIIntent.addTransaction,
        displayName: '自動智慧記帳',
        example: '午餐吃排骨飯 100 元',
      );
      reclassifyWf = StubWorkflow(
        intent: AIIntent.reclassifyReceipts,
        displayName: '發票類別智慧矯正',
        example: '幫我把發票類別重新整理',
      );
      deleteWf = StubWorkflow(
        intent: AIIntent.deleteTransactions,
        displayName: '範圍批次刪除記帳',
        example: '幫我刪除昨天的餐飲消費',
      );
      orchestrator = AIOrchestrator(
        intentRouter: fakeRouter,
        workflows: [bookkeepingWf, reclassifyWf, deleteWf],
      );
    });

    test('當有 suspendedState 時，直接委派給該 workflow 的 resume', () async {
      final result = await orchestrator.handleInput(
        '選全聯',
        suspendedState: const StubSuspendedState(AIIntent.addTransaction),
      );

      expect(bookkeepingWf.resumeCalled, isTrue);
      expect(bookkeepingWf.startCalled, isFalse);
      expect(fakeRouter.lastInput, isNull);
      expect(result, isA<WorkflowCompleted>());
    });

    test('新增記帳意圖分發至 BookkeepingWorkflow 並動態傳遞可用能力描述至 Router', () async {
      fakeRouter.mockedIntent = AIIntent.addTransaction;

      final result = await orchestrator.handleInput('午餐吃 100 元');

      expect(fakeRouter.lastInput?.availableWorkflows.length, 3);
      expect(bookkeepingWf.startCalled, isTrue);
      expect(reclassifyWf.startCalled, isFalse);
      expect(result, isA<WorkflowCompleted>());
    });

    test('發票矯正意圖分發至 ReceiptReclassifyWorkflow', () async {
      fakeRouter.mockedIntent = AIIntent.reclassifyReceipts;

      final result = await orchestrator.handleInput('整理發票項目');

      expect(reclassifyWf.startCalled, isTrue);
      expect(bookkeepingWf.startCalled, isFalse);
      expect(deleteWf.startCalled, isFalse);
      expect(result, isA<WorkflowCompleted>());
    });

    test('範圍刪除意圖分發至 DeleteTransactionsWorkflow', () async {
      fakeRouter.mockedIntent = AIIntent.deleteTransactions;

      final result = await orchestrator.handleInput('幫我刪除昨天的帳目');

      expect(deleteWf.startCalled, isTrue);
      expect(bookkeepingWf.startCalled, isFalse);
      expect(reclassifyWf.startCalled, isFalse);
      expect(result, isA<WorkflowCompleted>());
    });

    test('未支援意圖時，動態依據已註冊 workflows 組裝友善引導訊息', () async {
      fakeRouter.mockedIntent = AIIntent.unsupported;

      final result = await orchestrator.handleInput('明天會下雨嗎？');

      expect(bookkeepingWf.startCalled, isFalse);
      expect(reclassifyWf.startCalled, isFalse);
      expect(deleteWf.startCalled, isFalse);
      expect(result, isA<WorkflowCompleted>());
      final completed = result as WorkflowCompleted;
      expect(completed.message, contains('自動智慧記帳'));
      expect(completed.message, contains('發票類別智慧矯正'));
      expect(completed.message, contains('範圍批次刪除記帳'));
    });
  });
}
