import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class IntentRouterInput {
  final String userInput;
  final List<WorkflowDescriptor> availableWorkflows;

  const IntentRouterInput({
    required this.userInput,
    required this.availableWorkflows,
  });
}

class IntentRouterResult {
  final AIIntent intent;
  final String explanation;

  const IntentRouterResult({
    required this.intent,
    required this.explanation,
  });

  factory IntentRouterResult.fromMap(Map<String, dynamic> map) {
    return IntentRouterResult(
      intent: AIIntent.fromString(map['intent'] as String?),
      explanation: (map['explanation'] as String?) ?? '',
    );
  }
}

class IntentRouterAgent
    extends BaseAgent<IntentRouterInput, IntentRouterResult> {
  IntentRouterAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'IntentRouter',
          provider,
          category: ApiLogCategory.aiIntentRouter,
          logManager: logManager,
        );

  @override
  Future<IntentRouterResult> execute(
    IntentRouterInput input, {
    void Function(String)? onChunk,
  }) async {
    final systemPrompt =
        buildIntentRouterSystemPrompt(input.availableWorkflows);
    final userPrompt = buildIntentRouterUserPrompt(input.userInput);

    try {
      final map = await executeJsonObject(
        userPrompt,
        systemPrompt,
        onChunk: onChunk,
      );
      return IntentRouterResult.fromMap(map);
    } catch (_) {
      return const IntentRouterResult(
        intent: AIIntent.unsupported,
        explanation: '無法確定意圖',
      );
    }
  }
}
