import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/intent_router_agent.dart';

class AIOrchestrator {
  final IntentRouterAgent _intentRouter;
  final Map<AIIntent, IAIWorkflow> _workflows;
  final List<WorkflowDescriptor> _descriptors;

  AIOrchestrator({
    required IntentRouterAgent intentRouter,
    required List<IAIWorkflow> workflows,
  })  : _intentRouter = intentRouter,
        _workflows = {for (final w in workflows) w.descriptor.intent: w},
        _descriptors = workflows.map((w) => w.descriptor).toList(growable: false);

  Future<WorkflowStepResult> handleInput(
    String input, {
    WorkflowSuspendedState? suspendedState,
    void Function(String step)? onProgress,
  }) async {
    // 1. 若當前已有處於掛起等待狀態的工作流，直接委派 resume
    if (suspendedState != null) {
      final workflow = _workflows[suspendedState.intent];
      if (workflow != null) {
        return workflow.resume(input, suspendedState, onProgress: onProgress);
      }
    }

    // 2. 無掛起任務：透過意圖路由器動態依已註冊能力分析使用者意圖
    onProgress?.call('正在理解您的需求...');
    final routerResult = await _intentRouter.execute(
      IntentRouterInput(
        userInput: input,
        availableWorkflows: _descriptors,
      ),
    );

    if (routerResult.intent == AIIntent.unsupported) {
      return WorkflowCompleted(
        message: _buildUnsupportedGuidanceMessage(),
      );
    }

    // 3. 取得意圖對應的工作流並啟動
    final workflow = _workflows[routerResult.intent];
    if (workflow == null) {
      return WorkflowCompleted(
        message: '尚未實作此意圖處理器: ${routerResult.intent.name}',
      );
    }

    return workflow.start(input, onProgress: onProgress);
  }

  String _buildUnsupportedGuidanceMessage() {
    if (_descriptors.isEmpty) {
      return '抱歉，目前尚未啟用任何 AI 功能。';
    }
    final capabilities = _descriptors.map((d) {
      final example = d.examples.isNotEmpty ? '（例如：${d.examples.first}）' : '';
      return '「${d.displayName}」$example';
    }).join('、');

    return '抱歉，我目前支援$capabilities。\n請問需要我協助您哪一項呢？';
  }
}
