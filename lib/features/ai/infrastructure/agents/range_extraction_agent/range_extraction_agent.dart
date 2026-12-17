import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class RangeExtractionAgent
    extends BaseAgent<RangeExtractionInput, RangeExtractionResult> {
  RangeExtractionAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'RangeExtraction',
          provider,
          category: ApiLogCategory.aiRangeDelete,
          logManager: logManager,
        );

  @override
  Future<RangeExtractionResult> execute(
    RangeExtractionInput input, {
    void Function(String)? onChunk,
  }) async {
    final map = await executeJsonObject(
      buildRangeExtractionUserPrompt(input),
      buildRangeExtractionSystemPrompt(),
      onChunk: onChunk,
    );
    final status = (map['status'] as String?)?.trim().toLowerCase();

    if (status == 'need_clarification') {
      final question = (map['clarification_question'] as String?)?.trim();
      return RangeExtractionNeedsClarification(
        (question != null && question.isNotEmpty)
            ? question
            : '請明確指定您要刪除的範圍（例如日期區間、分類或關鍵字）。',
      );
    }

    final rawCriteria = map['criteria'];
    if (rawCriteria is! Map<String, dynamic>) {
      return const RangeExtractionNeedsClarification(
        '未能辨識出有效的刪除條件，請重新說明日期、分類或關鍵字範圍。',
      );
    }

    final selectionMode =
        DeleteSelectionMode.fromString(map['selection_mode'] as String?);
    return RangeExtracted(
      TransactionQueryCriteria.fromJson(rawCriteria),
      selectionMode: selectionMode,
    );
  }
}
