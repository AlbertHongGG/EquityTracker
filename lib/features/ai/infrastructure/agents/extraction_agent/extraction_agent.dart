import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/extraction_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class ExtractionInput {
  final String text;
  final List<AICategoryRef> categories;
  final DateTime currentDate;

  ExtractionInput({
    required this.text,
    this.categories = const [],
    DateTime? currentDate,
  }) : currentDate = currentDate ?? DateTime.now();
}

class ExtractionAgent
    extends BaseAgent<ExtractionInput, List<AITransactionDraft>> {
  ExtractionAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'Extraction',
          provider,
          category: ApiLogCategory.aiExtraction,
          logManager: logManager,
        );

  @override
  Future<List<AITransactionDraft>> execute(
    ExtractionInput input, {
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

    final systemPrompt =
        buildSystemPrompt(input.categories, fallbackCategoryId, today);
    final userPrompt = buildUserPrompt(input.text);

    final jsonArray = await executeJsonArray(
      userPrompt,
      systemPrompt,
      onChunk: onChunk,
    );
    return jsonArray
        .map((map) => AITransactionDraft.fromMap(map as Map<String, dynamic>))
        .toList();
  }
}
