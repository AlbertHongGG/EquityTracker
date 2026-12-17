import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 確認階段「更正範圍／去重／微調候選清單」輸入契約
class RangeRevisionInput {
  final String userReply;
  final DateTime currentDate;
  final List<AICategoryRef> categories;
  final TransactionQueryCriteria previousCriteria;
  final String previousRangeLabel;
  final DeleteSelectionMode currentSelectionMode;
  final List<AITransactionSummary> currentCandidates;

  const RangeRevisionInput({
    required this.userReply,
    required this.currentDate,
    required this.categories,
    required this.previousCriteria,
    required this.previousRangeLabel,
    this.currentSelectionMode = DeleteSelectionMode.allMatched,
    this.currentCandidates = const [],
  });
}

/// 確認階段自然語言回覆判定結果 (Sealed class)
sealed class RangeRevisionDecision {
  const RangeRevisionDecision();
}

/// 局部修訂查詢條件（疊加、覆蓋或清除部分條件，並可同步切換選取模式）
final class RefineRangeDecision extends RangeRevisionDecision {
  final TransactionQueryPatch patch;
  final DeleteSelectionMode? selectionMode;

  const RefineRangeDecision(
    this.patch, {
    this.selectionMode,
  });
}

/// 完全重新選取範圍（以全新條件取代上一輪條件，不殘留舊欄位）
final class ReplaceRangeDecision extends RangeRevisionDecision {
  final TransactionQueryCriteria newCriteria;
  final DeleteSelectionMode selectionMode;

  const ReplaceRangeDecision(
    this.newCriteria, {
    this.selectionMode = DeleteSelectionMode.allMatched,
  });
}

/// 零 DB 重查之候選清單微調（切換去重/全刪、排除特定 ID、或僅保留特定 ID）
final class FilterCandidatesDecision extends RangeRevisionDecision {
  final DeleteSelectionMode? selectionMode;
  final List<int> excludeIds;
  final List<int> keepOnlyIds;

  const FilterCandidatesDecision({
    this.selectionMode,
    this.excludeIds = const [],
    this.keepOnlyIds = const [],
  });

  bool get hasAnyAction =>
      selectionMode != null || excludeIds.isNotEmpty || keepOnlyIds.isNotEmpty;
}

/// 使用者以自然語言表達取消（如「算了」「不要刪」）
final class CancelRevisionDecision extends RangeRevisionDecision {
  const CancelRevisionDecision();
}

/// 使用者以自然語言表達確認（高風險操作維持必須顯式點擊確認按鈕之安全邊界）
final class ConfirmHintDecision extends RangeRevisionDecision {
  const ConfirmHintDecision();
}

/// 語意不明，維持原確認卡片並追問釐清
final class RevisionClarificationDecision extends RangeRevisionDecision {
  final String question;

  const RevisionClarificationDecision(this.question);
}
