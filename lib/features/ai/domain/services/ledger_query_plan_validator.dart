import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';

/// 帳本問答查詢計畫驗證結果
sealed class LedgerQueryPlanValidationResult {
  const LedgerQueryPlanValidationResult();
}

final class LedgerQueryPlanValid extends LedgerQueryPlanValidationResult {
  final LedgerQueryPlan plan;
  const LedgerQueryPlanValid(this.plan);
}

final class LedgerQueryPlanInvalid extends LedgerQueryPlanValidationResult {
  final String reason;
  const LedgerQueryPlanInvalid(this.reason);
}

/// 查詢計畫確定性驗證器 (Pure Domain Service)
///
/// 過濾幻覺分類 ID、正規化關鍵字、修正反轉日期區間，
/// 並確保查詢至少具備一項實質篩選條件。
class LedgerQueryPlanValidator {
  const LedgerQueryPlanValidator();

  LedgerQueryPlanValidationResult validate(
    LedgerQueryPlan plan, {
    required List<AICategoryRef> validCategories,
  }) {
    final validIdSet = validCategories.map((c) => c.id).toSet();
    final filteredCategoryIds = plan.categoryIds
        .map((id) => id.trim())
        .where((id) => validIdSet.contains(id))
        .toSet()
        .toList(growable: false);

    final trimmedKeyword = plan.keyword?.trim();
    final normalizedKeyword =
        (trimmedKeyword == null || trimmedKeyword.isEmpty)
            ? null
            : trimmedKeyword;

    var startDate = plan.startDate;
    var endDate = plan.endDate;
    if (startDate != null && endDate != null && startDate.isAfter(endDate)) {
      final tmp = startDate;
      startDate = endDate;
      endDate = tmp;
    }

    final normalizedAspects = plan.aspects.isEmpty
        ? const {LedgerQueryAspect.overview}
        : Set<LedgerQueryAspect>.unmodifiable(plan.aspects);

    final normalizedPlan = LedgerQueryPlan(
      aspects: normalizedAspects,
      subjectLabel: plan.subjectLabel.trim().isEmpty
          ? (normalizedKeyword ?? '消費紀錄')
          : plan.subjectLabel.trim(),
      keyword: normalizedKeyword,
      categoryIds: filteredCategoryIds,
      startDate: startDate,
      endDate: endDate,
      isExpense: plan.isExpense,
    );

    if (!normalizedPlan.hasSubstantiveFilter) {
      return const LedgerQueryPlanInvalid(
        '查詢條件過於寬泛，請指定具體的店家、品項名稱、分類或時間範圍。',
      );
    }

    return LedgerQueryPlanValid(normalizedPlan);
  }
}
