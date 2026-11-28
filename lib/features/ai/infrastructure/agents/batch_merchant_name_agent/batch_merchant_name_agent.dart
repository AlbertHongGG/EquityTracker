import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class BatchMerchantNameAgent
    extends BaseAgent<BatchMerchantNameInput, List<MerchantNameProposal>> {
  BatchMerchantNameAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'BatchMerchantName',
          provider,
          category: ApiLogCategory.aiTitleCorrection,
          logManager: logManager,
        );

  @override
  Future<List<MerchantNameProposal>> execute(
    BatchMerchantNameInput input, {
    void Function(String)? onChunk,
  }) async {
    if (input.candidates.isEmpty) return const [];

    final jsonList = await executeJsonArray(
      buildBatchMerchantNameUserPrompt(input),
      buildBatchMerchantNameSystemPrompt(),
      onChunk: onChunk,
    );

    return jsonList
        .whereType<Map<String, dynamic>>()
        .map(MerchantNameProposal.fromMap)
        .where((p) => p.groupKey.isNotEmpty)
        .toList();
  }
}
