import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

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

  return List<RawProposalPatch>.unmodifiable(patches);
}
