import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/utils/ai_json_parsers.dart';

class ModificationRevisionInput {
  final String userReply;
  final DateTime currentDate;
  final TransactionQueryCriteria currentCriteria;
  final List<TransactionModificationProposal> currentProposals;
  final List<AICategoryRef> categories;

  const ModificationRevisionInput({
    required this.userReply,
    required this.currentDate,
    required this.currentCriteria,
    required this.currentProposals,
    required this.categories,
  });
}

/// 確認前修訂循環 (Cycle B) 的意圖決策 (Sealed Class)
sealed class ModificationRevisionDecision {
  const ModificationRevisionDecision();
}

/// 修訂篩選範圍（套用補丁後重查 DB 與重新提案）
final class ReviseScopeDecision extends ModificationRevisionDecision {
  final TransactionQueryPatch patch;

  const ReviseScopeDecision(this.patch);
}

/// 在目前鎖定的提案上直接剔除、微調欄位或互換順序（不重查 DB）
final class AdjustProposalsDecision extends ModificationRevisionDecision {
  final List<int> excludeIds;
  final List<RawProposalPatch> overrides;
  final (int, int)? swapPair;

  const AdjustProposalsDecision({
    this.excludeIds = const [],
    this.overrides = const [],
    this.swapPair,
  });

  bool get hasAnyAction =>
      excludeIds.isNotEmpty || overrides.isNotEmpty || swapPair != null;
}

/// 使用者大幅更換修改規則，以整理後的需求從頭重新解析
final class ReplaceModificationRequestDecision
    extends ModificationRevisionDecision {
  final String rewrittenPrompt;

  const ReplaceModificationRequestDecision(this.rewrittenPrompt);
}

/// 使用者以文字表達同意（防誤觸：引導點擊確認按鈕）
final class ConfirmModificationHintDecision
    extends ModificationRevisionDecision {
  const ConfirmModificationHintDecision();
}

/// 使用者表達取消
final class CancelModificationDecision extends ModificationRevisionDecision {
  const CancelModificationDecision();
}

/// 無法判別微調意圖，反問使用者
final class RevisionClarificationDecision extends ModificationRevisionDecision {
  final String question;

  const RevisionClarificationDecision(this.question);
}

ModificationRevisionDecision parseModificationRevisionJson(
  Map<String, dynamic> map,
) {
  final action = (map['action'] as String?)?.trim().toLowerCase();

  switch (action) {
    case 'cancel':
      return const CancelModificationDecision();
    case 'confirm_hint':
      return const ConfirmModificationHintDecision();
    case 'revise_scope':
      final rawPatch = map['criteria_patch'];
      if (rawPatch is Map<String, dynamic>) {
        final patch = TransactionQueryPatch.fromJson(rawPatch);
        if (!patch.isEmpty) {
          return ReviseScopeDecision(patch);
        }
      }
      return const RevisionClarificationDecision(
        '請說明您希望如何調整篩選範圍（例如日期、分類、金額或關鍵字）。',
      );
    case 'adjust_proposals':
      final rawExclude = map['exclude_ids'];
      final excludeIds = <int>[];
      if (rawExclude is List) {
        for (final item in rawExclude) {
          final parsed = AiJsonParsers.parseInt(item);
          if (parsed != null) excludeIds.add(parsed);
        }
      }

      final rawOverrides = map['overrides'];
      final overrides = <RawProposalPatch>[];
      if (rawOverrides is List) {
        for (final item in rawOverrides) {
          if (item is! Map<String, dynamic>) continue;
          final txId = AiJsonParsers.parseInt(item['transaction_id']);
          if (txId == null) continue;
          overrides.add(
            RawProposalPatch(
              transactionId: txId,
              title: AiJsonParsers.parseNonEmptyString(item['title']),
              note: AiJsonParsers.parseNonEmptyString(item['note']),
              clearNote: item['clear_note'] == true,
              amount: AiJsonParsers.parseNum(item['amount']),
              currencyCode:
                  AiJsonParsers.parseNonEmptyString(item['currency_code']),
              categoryId:
                  AiJsonParsers.parseNonEmptyString(item['category_id']),
              date: AiJsonParsers.parseDate(item['date']),
            ),
          );
        }
      }

      (int, int)? swapPair;
      final rawSwap = map['swap_pair'];
      if (rawSwap is List && rawSwap.length == 2) {
        final a = AiJsonParsers.parseInt(rawSwap[0]);
        final b = AiJsonParsers.parseInt(rawSwap[1]);
        if (a != null && b != null && a != b) {
          swapPair = (a, b);
        }
      }

      final decision = AdjustProposalsDecision(
        excludeIds: List<int>.unmodifiable(excludeIds),
        overrides: List<RawProposalPatch>.unmodifiable(overrides),
        swapPair: swapPair,
      );
      if (decision.hasAnyAction) return decision;
      return const RevisionClarificationDecision(
        '請明確說明要排除哪一筆，或要將哪一筆的哪個欄位改成什麼。',
      );
    case 'replace_request':
      final rewritten = AiJsonParsers.parseNonEmptyString(
        map['rewritten_prompt'],
      );
      if (rewritten != null) {
        return ReplaceModificationRequestDecision(rewritten);
      }
      return const RevisionClarificationDecision('請重新說明您想修改的帳務條件與目標。');
    default:
      final question = AiJsonParsers.parseNonEmptyString(
            map['clarification_question'],
          ) ??
          '請問您是想調整篩選條件、微調某筆修改內容，還是點擊下方按鈕確認或取消？';
      return RevisionClarificationDecision(question);
  }
}
