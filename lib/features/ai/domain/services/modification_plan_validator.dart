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
    if (spec.amount != null && spec.amount! < 0) {
      return const ModificationPlanInvalid('修改後的金額不能為負數，請重新確認。');
    }

    String? sanitizedCurrency;
    if (spec.currencyCode != null && spec.currencyCode!.trim().isNotEmpty) {
      final resolved = CurrencyRegistry.tryOf(spec.currencyCode!.trim());
      if (resolved == null) {
        return ModificationPlanInvalid(
          '不支援的目標幣別「${spec.currencyCode}」，請重新確認。',
        );
      }
      sanitizedCurrency = resolved.code;
    }

    final rawCat = spec.categoryId?.trim();
    final hasValidCat = rawCat != null && validCategoryIds.contains(rawCat);
    final shouldFallbackInfer =
        rawCat != null && rawCat.isNotEmpty && !hasValidCat;

    final sanitizedSpec = UniformModificationSpec(
      title: _cleanNonEmpty(spec.title),
      note: _cleanNonEmpty(spec.note),
      clearNote: spec.clearNote,
      amount: spec.amount,
      currencyCode: sanitizedCurrency,
      categoryId: hasValidCat ? rawCat : null,
      date: spec.date,
      needsCategoryInference:
          spec.needsCategoryInference || shouldFallbackInfer,
      semanticHint: _cleanNonEmpty(spec.semanticHint),
    );

    if (!sanitizedSpec.hasSubstantiveChange) {
      return const ModificationPlanInvalid(
        '請說明您希望修改的目標欄位與內容。',
      );
    }

    return ModificationPlanValid(
      criteria: criteria,
      editSpec: sanitizedSpec,
    );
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
      final item = spec.items[i];
      if (item.amount != null && item.amount! < 0) {
        return ModificationPlanInvalid(
          '第 ${i + 1} 筆修改後的金額不能為負數，請重新確認。',
        );
      }

      String? sanitizedCurrency;
      if (item.currencyCode != null && item.currencyCode!.trim().isNotEmpty) {
        final resolved = CurrencyRegistry.tryOf(item.currencyCode!.trim());
        if (resolved == null) {
          return ModificationPlanInvalid(
            '第 ${i + 1} 筆目標幣別「${item.currencyCode}」不支援，請重新確認。',
          );
        }
        sanitizedCurrency = resolved.code;
      }

      final rawCat = item.categoryId?.trim();
      final hasValidCat = rawCat != null && validCategoryIds.contains(rawCat);
      final shouldFallbackInfer =
          rawCat != null && rawCat.isNotEmpty && !hasValidCat;

      sanitizedItems.add(
        OrderedModificationItem(
          orderIndex: i,
          title: _cleanNonEmpty(item.title),
          note: _cleanNonEmpty(item.note),
          clearNote: item.clearNote,
          amount: item.amount,
          currencyCode: sanitizedCurrency,
          categoryId: hasValidCat ? rawCat : null,
          date: item.date,
          needsCategoryInference:
              item.needsCategoryInference || shouldFallbackInfer,
          semanticHint: _cleanNonEmpty(item.semanticHint),
        ),
      );
    }

    final sanitizedSpec = OrderedModificationSpec(
      items: List<OrderedModificationItem>.unmodifiable(sanitizedItems),
    );

    if (!sanitizedSpec.hasSubstantiveChange) {
      return const ModificationPlanInvalid('請提供至少一項具體的修改內容。');
    }

    return ModificationPlanValid(
      criteria: criteria,
      editSpec: sanitizedSpec,
    );
  }

  String? _cleanNonEmpty(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
