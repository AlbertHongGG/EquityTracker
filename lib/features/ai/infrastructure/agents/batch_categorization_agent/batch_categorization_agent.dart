import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/utils/ai_json_parsers.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_categorization_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class BatchCategorizationInput {
  final List<AITransactionSummary> items;
  final List<AICategoryRef> categories;
  final String fallbackCategoryId;

  BatchCategorizationInput({
    required this.items,
    required this.categories,
    required this.fallbackCategoryId,
  });
}

class CategorizedProposal {
  final int transactionId;
  final String categoryId;

  const CategorizedProposal({
    required this.transactionId,
    required this.categoryId,
  });
}

class BatchCategorizationAgent
    extends BaseAgent<BatchCategorizationInput, List<CategorizedProposal>> {
  BatchCategorizationAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'BatchCategorization',
          provider,
          category: ApiLogCategory.aiCategoryCorrection,
          logManager: logManager,
        );

  @override
  Future<List<CategorizedProposal>> execute(
    BatchCategorizationInput input, {
    void Function(String)? onChunk,
  }) async {
    if (input.items.isEmpty) return [];

    // 建立雙向短代碼映射 (c1..cN <-> 真實 categoryId)，避免 LLM 抄寫 36 字元 UUID
    final codeToCategoryId = <String, String>{};
    final codedCategories = <({String code, String name})>[];
    String? fallbackCode;

    for (var i = 0; i < input.categories.length; i++) {
      final cat = input.categories[i];
      final code = 'c${i + 1}';
      codeToCategoryId[code] = cat.id;
      codedCategories.add((code: code, name: cat.name));
      if (cat.id == input.fallbackCategoryId) {
        fallbackCode = code;
      }
    }
    fallbackCode ??= codedCategories.isNotEmpty ? codedCategories.first.code : 'c1';

    final jsonList = await executeJsonArray(
      buildBatchCategorizationUserPrompt(input.items),
      buildBatchCategorizationSystemPrompt(codedCategories, fallbackCode),
      onChunk: onChunk,
    );

    final proposals = <CategorizedProposal>[];
    for (final raw in jsonList) {
      if (raw is! Map<String, dynamic>) continue;
      final txId = AiJsonParsers.parseInt(raw['id']);
      if (txId == null) continue;

      final rawCode = AiJsonParsers.parseNonEmptyString(raw['c'])?.toLowerCase();
      final resolvedCategoryId = (rawCode != null &&
              codeToCategoryId.containsKey(rawCode))
          ? codeToCategoryId[rawCode]!
          : input.fallbackCategoryId;

      // r (前置微推論短語) 刻意僅保留於 LLM 回應與 API Log，不滲入領域模型與 UI
      proposals.add(
        CategorizedProposal(
          transactionId: txId,
          categoryId: resolvedCategoryId,
        ),
      );
    }

    return proposals;
  }
}
