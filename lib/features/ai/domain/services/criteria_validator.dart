import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 查詢條件確定性驗證結果 (Sealed class)
sealed class CriteriaValidationResult {
  const CriteriaValidationResult();
}

/// 驗證通過，附帶已淨化（移除非法分類 ID 與空白關鍵字）之條件
final class CriteriaValid extends CriteriaValidationResult {
  final TransactionQueryCriteria criteria;

  const CriteriaValid(this.criteria);
}

/// 驗證未通過，附帶給使用者的明確引導原因
final class CriteriaInvalid extends CriteriaValidationResult {
  final String reason;

  const CriteriaInvalid(this.reason);
}

/// 查詢條件確定性驗證器 (Domain Service)
///
/// 零 LLM 成本、100% 確定性守門員：
/// 1. 過濾不存在的幻覺分類 ID。
/// 2. 禁止空條件或僅有 `isExpense` 單一布林條件（防誤刪全表）。
/// 3. 檢查日期起訖順序與金額上下限合理性。
class CriteriaValidator {
  static const int maxLimit = 500;

  const CriteriaValidator();

  CriteriaValidationResult validate(
    TransactionQueryCriteria raw, {
    required Set<String> validCategoryIds,
  }) {
    final sanitizedCategoryIds = raw.categoryIds
        .where(validCategoryIds.contains)
        .toSet()
        .toList(growable: false);

    final trimmedKeyword = raw.keyword?.trim();
    final sanitizedKeyword =
        (trimmedKeyword != null && trimmedKeyword.isNotEmpty)
            ? trimmedKeyword
            : null;

    final rawCurrency = raw.currencyCode?.trim();
    String? sanitizedCurrencyCode;
    if (rawCurrency != null && rawCurrency.isNotEmpty) {
      final resolved = CurrencyRegistry.tryOf(rawCurrency);
      if (resolved == null) {
        return CriteriaInvalid('不支援的幣別代碼「$rawCurrency」，請確認後再試。');
      }
      sanitizedCurrencyCode = resolved.code;
    }

    if (raw.limit != null && (raw.limit! <= 0 || raw.limit! > maxLimit)) {
      return const CriteriaInvalid(
        '查詢筆數上限必須介於 1 ~ 500 筆之間，請重新指定。',
      );
    }

    final sanitized = TransactionQueryCriteria(
      startDate: raw.startDate,
      endDate: raw.endDate,
      categoryIds: sanitizedCategoryIds,
      minAmount: raw.minAmount,
      maxAmount: raw.maxAmount,
      keyword: sanitizedKeyword,
      isExpense: raw.isExpense,
      currencyCode: sanitizedCurrencyCode,
      limit: raw.limit,
    );

    if (!sanitized.hasSubstantiveFilter) {
      return const CriteriaInvalid(
        '請指定明確的篩選範圍（例如日期區間、分類、金額、關鍵字或最新筆數）。',
      );
    }

    if (sanitized.startDate != null &&
        sanitized.endDate != null &&
        sanitized.startDate!.isAfter(sanitized.endDate!)) {
      return const CriteriaInvalid(
        '指定的起訖日期順序有誤（起始日不能晚於結束日），請重新指定時間範圍。',
      );
    }

    if ((sanitized.minAmount != null && sanitized.minAmount! < 0) ||
        (sanitized.maxAmount != null && sanitized.maxAmount! < 0)) {
      return const CriteriaInvalid(
        '金額條件不能為負數，請重新指定金額範圍。',
      );
    }

    if (sanitized.minAmount != null &&
        sanitized.maxAmount != null &&
        sanitized.minAmount! > sanitized.maxAmount!) {
      return const CriteriaInvalid(
        '金額上下限範圍矛盾（最低金額高於最高金額），請重新確認金額條件。',
      );
    }

    return CriteriaValid(sanitized);
  }
}
