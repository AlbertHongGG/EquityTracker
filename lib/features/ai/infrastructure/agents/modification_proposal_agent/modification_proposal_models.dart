import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/utils/ai_json_parsers.dart';

class ModificationProposalInput {
  final String originalRequest;
  final ModificationEditSpec editSpec;
  final List<AITransactionSummary> matchedTransactions;
  final List<AICategoryRef> categories;
  final Map<int, Set<ModificationField>> allowedFieldsByTxId;
  final List<String> clarificationHistory;

  const ModificationProposalInput({
    required this.originalRequest,
    required this.editSpec,
    required this.matchedTransactions,
    required this.categories,
    required this.allowedFieldsByTxId,
    this.clarificationHistory = const [],
  });
}

List<RawProposalPatch> parseModificationProposalJson(
  Map<String, dynamic> map,
) {
  final rawList = map['proposals'];
  if (rawList is! List) {
    return const [];
  }

  final patches = <RawProposalPatch>[];
  for (final item in rawList) {
    if (item is! Map<String, dynamic>) continue;
    final txId = AiJsonParsers.parseInt(item['transaction_id']);
    if (txId == null) continue;

    patches.add(
      RawProposalPatch(
        transactionId: txId,
        title: AiJsonParsers.parseNonEmptyString(item['title']),
        note: AiJsonParsers.parseNonEmptyString(item['note']),
        clearNote: item['clear_note'] == true,
        amount: AiJsonParsers.parseNum(item['amount']),
        currencyCode: AiJsonParsers.parseNonEmptyString(item['currency_code']),
        categoryId: AiJsonParsers.parseNonEmptyString(item['category_id']),
        date: AiJsonParsers.parseDate(item['date']),
      ),
    );
  }

  return List<RawProposalPatch>.unmodifiable(patches);
}
