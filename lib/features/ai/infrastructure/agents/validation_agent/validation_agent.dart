import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/validation_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class ValidationInput {
  final AITransactionDraft record;

  ValidationInput({required this.record});
}

class ValidationResult {
  final bool isValid;
  final String? question;

  ValidationResult({
    required this.isValid,
    this.question,
  });

  factory ValidationResult.fromMap(Map<String, dynamic> map) {
    return ValidationResult(
      isValid: map['isValid'] as bool? ?? false,
      question: map['question'] as String?,
    );
  }
}

class ValidationAgent extends BaseAgent<ValidationInput, ValidationResult> {
  ValidationAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'Validation',
          provider,
          category: ApiLogCategory.aiValidation,
          logManager: logManager,
        );

  @override
  Future<ValidationResult> execute(
    ValidationInput input, {
    void Function(String)? onChunk,
  }) async {
    final map = await executeJsonObject(
      buildUserPrompt(input),
      buildSystemPrompt(),
      onChunk: onChunk,
    );
    return ValidationResult.fromMap(map);
  }
}
