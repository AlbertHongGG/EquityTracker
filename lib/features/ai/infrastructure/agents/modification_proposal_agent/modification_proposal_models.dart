import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

class ModificationProposalInput {
  final String originalRequest;
  final ModificationEditSpec editSpec;
  final List<AITransactionSummary> matchedTransactions;
  final List<AICategoryRef> categories;
  final Map<int, Set<ModificationField>> allowedFieldsByTxId;

  const ModificationProposalInput({
    required this.originalRequest,
    required this.editSpec,
    required this.matchedTransactions,
    required this.categories,
    required this.allowedFieldsByTxId,
  });
}

sealed class ModificationProposalResult {
  const ModificationProposalResult();
}

final class ModificationProposalReady extends ModificationProposalResult {
  final List<RawProposalPatch> patches;

  const ModificationProposalReady(this.patches);
}

final class ModificationProposalNeedsClarification
    extends ModificationProposalResult {
  final String question;

  const ModificationProposalNeedsClarification(this.question);
}

num? _parseNum(dynamic raw) {
  if (raw is num) return raw;
  if (raw is String) return num.tryParse(raw.trim());
  return null;
}

String? _parseString(dynamic raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

DateTime? _parseDate(dynamic raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw.trim());
}

ModificationProposalResult parseModificationProposalJson(
  Map<String, dynamic> map,
) {
  final status = (map['status'] as String?)?.trim().toLowerCase();
  if (status == 'need_clarification') {
    final question = _parseString(map['clarification_question']) ??
        '部分交易的對應方式不夠明確，請再確認您希望如何修改。';
    return ModificationProposalNeedsClarification(question);
  }

  final rawList = map['proposals'];
  if (rawList is! List) {
    return const ModificationProposalReady([]);
  }

  final patches = <RawProposalPatch>[];
  for (final item in rawList) {
    if (item is! Map<String, dynamic>) continue;
    final rawId = item['transaction_id'];
    final txId = rawId is int
        ? rawId
        : (rawId is String ? int.tryParse(rawId.trim()) : null);
    if (txId == null) continue;

    patches.add(
      RawProposalPatch(
        transactionId: txId,
        title: _parseString(item['title']),
        note: _parseString(item['note']),
        clearNote: item['clear_note'] == true,
        amount: _parseNum(item['amount']),
        currencyCode: _parseString(item['currency_code']),
        categoryId: _parseString(item['category_id']),
        date: _parseDate(item['date']),
      ),
    );
  }

  return ModificationProposalReady(List<RawProposalPatch>.unmodifiable(patches));
}
