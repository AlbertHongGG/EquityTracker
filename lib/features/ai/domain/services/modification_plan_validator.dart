import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_validator.dart';

/// 修改計畫確定論驗證結果 (Sealed Class)
sealed class ModificationPlanValidationResult {
  const ModificationPlanValidationResult();
}

final class ModificationPlanValid extends ModificationPlanValidationResult {
  final TransactionQueryCriteria criteria;
  final ModificationEditSpec editSpec;

  const ModificationPlanValid({
    required this.criteria,
    required this.editSpec,
  });
}

final class ModificationPlanInvalid extends ModificationPlanValidationResult {
  final String reason;

  const ModificationPlanInvalid(this.reason);
}

/// 修改計畫確定論驗證器 (Domain Service)
///
/// 零 LLM 成本守門員：
/// 1. 復用 [CriteriaValidator] 驗證與淨化查詢條件。
/// 2. 確保具備至少一項實質修改目標，避免空修改。
/// 3. 攔截負數金額與非法幣別代碼。
/// 4. 過濾不存在之分類 ID（若附帶語意線索則自動轉交智慧分類推論）。
class ModificationPlanValidator {
  final CriteriaValidator _criteriaValidator;

  const ModificationPlanValidator({
    CriteriaValidator criteriaValidator = const CriteriaValidator(),
  }) : _criteriaValidator = criteriaValidator;

  ModificationPlanValidationResult validate(
    ModificationPlan raw, {
    required Set<String> validCategoryIds,
  }) {
    if (raw.needsClarification) {
      final q = raw.clarificationQuestion?.trim();
      return ModificationPlanInvalid(
        (q != null && q.isNotEmpty)
            ? q
            : '請補充您想修改的帳務條件與目標內容。',
      );
    }

    final criteriaResult = _criteriaValidator.validate(
      raw.criteria,
      validCategoryIds: validCategoryIds,
    );
    if (criteriaResult is CriteriaInvalid) {
      return ModificationPlanInvalid(criteriaResult.reason);
    }
    final sanitizedCriteria = (criteriaResult as CriteriaValid).criteria;

    final spec = raw.editSpec;
    if (spec == null || !spec.hasSubstantiveChange) {
      return const ModificationPlanInvalid(
        '請說明您希望修改哪些欄位以及新的內容（例如名稱、金額、類別或備註）。',
      );
    }

    return switch (spec) {
      UniformModificationSpec s => _validateUniform(
          s,
          sanitizedCriteria,
          validCategoryIds,
        ),
      OrderedModificationSpec s => _validateOrdered(
          s,
          sanitizedCriteria,
          validCategoryIds,
        ),
    };
  }

  ModificationPlanValidationResult _validateUniform(
    UniformModificationSpec spec,
    TransactionQueryCriteria criteria,
    Set<String> validCategoryIds,
  ) {
    final (:changes, :error) = _validateChanges(
      spec.changes,
      validCategoryIds: validCategoryIds,
    );
    if (error != null) return ModificationPlanInvalid(error);

    final sanitizedSpec = UniformModificationSpec(changes: changes!);
    if (!sanitizedSpec.hasSubstantiveChange) {
      return const ModificationPlanInvalid('請說明您希望修改的目標欄位與內容。');
    }

    return ModificationPlanValid(criteria: criteria, editSpec: sanitizedSpec);
  }

  ModificationPlanValidationResult _validateOrdered(
    OrderedModificationSpec spec,
    TransactionQueryCriteria criteria,
    Set<String> validCategoryIds,
  ) {
    if (spec.items.isEmpty) {
      return const ModificationPlanInvalid('請提供欲逐筆修改的目標項目內容。');
    }

    final sanitizedItems = <OrderedModificationItem>[];
    for (var i = 0; i < spec.items.length; i++) {
      final (:changes, :error) = _validateChanges(
        spec.items[i].changes,
        validCategoryIds: validCategoryIds,
        itemPrefix: '第 ${i + 1} 筆',
      );
      if (error != null) return ModificationPlanInvalid(error);

      sanitizedItems.add(
        OrderedModificationItem(orderIndex: i, changes: changes!),
      );
    }

    final sanitizedSpec = OrderedModificationSpec(
      items: List<OrderedModificationItem>.unmodifiable(sanitizedItems),
    );
    if (!sanitizedSpec.hasSubstantiveChange) {
      return const ModificationPlanInvalid('請提供至少一項具體的修改內容。');
    }

    return ModificationPlanValid(criteria: criteria, editSpec: sanitizedSpec);
  }

  ({ModificationFieldChanges? changes, String? error}) _validateChanges(
    ModificationFieldChanges raw, {
    required Set<String> validCategoryIds,
    String itemPrefix = '',
  }) {
    if (raw.amount != null && raw.amount! < 0) {
      return (
        changes: null,
        error: '$itemPrefix修改後的金額不能為負數，請重新確認。',
      );
    }

    String? sanitizedCurrency;
    if (raw.currencyCode != null && raw.currencyCode!.trim().isNotEmpty) {
      final resolved = CurrencyRegistry.tryOf(raw.currencyCode!.trim());
      if (resolved == null) {
        final msg = itemPrefix.isEmpty
            ? '不支援的目標幣別「${raw.currencyCode}」，請重新確認。'
            : '$itemPrefix目標幣別「${raw.currencyCode}」不支援，請重新確認。';
        return (changes: null, error: msg);
      }
      sanitizedCurrency = resolved.code;
    }

    final rawCat = raw.categoryId?.trim();
    final hasValidCat = rawCat != null && validCategoryIds.contains(rawCat);
    final shouldFallbackInfer =
        rawCat != null && rawCat.isNotEmpty && !hasValidCat;

    return (
      changes: ModificationFieldChanges(
        title: _cleanNonEmpty(raw.title),
        note: _cleanNonEmpty(raw.note),
        clearNote: raw.clearNote,
        amount: raw.amount,
        currencyCode: sanitizedCurrency,
        categoryId: hasValidCat ? rawCat : null,
        date: raw.date,
        needsCategoryInference:
            raw.needsCategoryInference || shouldFallbackInfer,
        semanticHint: _cleanNonEmpty(raw.semanticHint),
      ),
      error: null,
    );
  }

  String? _cleanNonEmpty(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
