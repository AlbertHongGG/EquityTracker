import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 確認階段「更正／重新選取範圍」輸入契約
class RangeRevisionInput {
  final String userReply;
  final DateTime currentDate;
  final List<AICategoryRef> categories;
  final TransactionQueryCriteria previousCriteria;
  final String previousRangeLabel;

  const RangeRevisionInput({
    required this.userReply,
    required this.currentDate,
    required this.categories,
    required this.previousCriteria,
    required this.previousRangeLabel,
  });
}

/// 確認階段自然語言回覆判定結果 (Sealed class)
sealed class RangeRevisionDecision {
  const RangeRevisionDecision();
}

/// 局部修訂（疊加、覆蓋或清除部分條件，未變動欄位由 Domain Patch 100% 保留）
final class RefineRangeDecision extends RangeRevisionDecision {
  final TransactionQueryPatch patch;

  const RefineRangeDecision(this.patch);
}

/// 完全重新選取範圍（以全新條件取代上一輪條件，不殘留舊欄位）
final class ReplaceRangeDecision extends RangeRevisionDecision {
  final TransactionQueryCriteria newCriteria;

  const ReplaceRangeDecision(this.newCriteria);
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
