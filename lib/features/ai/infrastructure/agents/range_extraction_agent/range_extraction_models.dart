import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 首次刪除範圍解析輸入契約
class RangeExtractionInput {
  final String userInput;
  final DateTime currentDate;
  final List<AICategoryRef> categories;

  const RangeExtractionInput({
    required this.userInput,
    required this.currentDate,
    required this.categories,
  });
}

/// 首次刪除範圍解析結果契約 (Sealed class)
sealed class RangeExtractionResult {
  const RangeExtractionResult();
}

/// 成功解析出候選查詢條件（後續仍須通過 CriteriaValidator 確定性驗證）
final class RangeExtracted extends RangeExtractionResult {
  final TransactionQueryCriteria criteria;

  const RangeExtracted(this.criteria);
}

/// 語意缺乏具體範圍，需要引導使用者補充
final class RangeExtractionNeedsClarification extends RangeExtractionResult {
  final String question;

  const RangeExtractionNeedsClarification(this.question);
}
