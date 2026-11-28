import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/correction_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class CorrectionInput {
  final AITransactionDraft record;
  final String answer;
  final String? question;
  final List<AICategoryRef> categories;
  final DateTime currentDate;

  CorrectionInput({
    required this.record,
    required this.answer,
    this.question,
    this.categories = const [],
    DateTime? currentDate,
  }) : currentDate = currentDate ?? DateTime.now();
}

class CorrectionResult {
  final AITransactionDraft record;

  CorrectionResult({required this.record});
}

class CorrectionAgent extends BaseAgent<CorrectionInput, CorrectionResult> {
  CorrectionAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'Correction',
          provider,
          category: ApiLogCategory.aiValidation,
          logManager: logManager,
        );

  @override
  Future<CorrectionResult> execute(
    CorrectionInput input, {
    void Function(String)? onChunk,
  }) async {
    final otherCategory = input.categories.firstWhere(
      (c) => c.name == '其他',
      orElse: () => input.categories.isNotEmpty
          ? input.categories.first
          : const AICategoryRef(id: 'unknown', name: 'Unknown'),
    );
    final fallbackCategoryId = otherCategory.id;
    final today = input.currentDate.toIso8601String().split('T').first;

    final map = await executeJsonObject(
      buildUserPrompt(input),
      buildSystemPrompt(input.categories, fallbackCategoryId, today),
      onChunk: onChunk,
    );
    return CorrectionResult(record: AITransactionDraft.fromMap(map));
  }
}
