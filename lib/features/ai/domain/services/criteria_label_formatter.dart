import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 查詢範圍決定論標籤格式化器 (Domain Service)
///
/// 直接從實際送入資料庫查詢的 [TransactionQueryCriteria] 與分類名稱組裝人類可讀標籤，
/// 徹底杜絕 LLM 自行編寫 `range_label` 時與實際查詢條件不一致的幻覺風險，
/// 保證「確認刪除(範圍)的項目嗎?」與 SQL 查詢條件 100% 一致。
class CriteriaLabelFormatter {
  const CriteriaLabelFormatter();

  String format(
    TransactionQueryCriteria criteria, {
    required List<AICategoryRef> categories,
  }) {
    final dateSegment = _formatDateSegment(criteria.startDate, criteria.endDate);
    final detailSegments = <String>[];

    if (criteria.categoryIds.isNotEmpty) {
      final categoryMap = {for (final c in categories) c.id: c.name};
      final names = criteria.categoryIds
          .map((id) => categoryMap[id])
          .whereType<String>()
          .toList();
      if (names.isNotEmpty) {
        detailSegments.add('「${names.join('、')}」分類');
      }
    }

    final keyword = criteria.keyword?.trim();
    if (keyword != null && keyword.isNotEmpty) {
      detailSegments.add('包含「$keyword」');
    }

    final amountSegment =
        _formatAmountSegment(criteria.minAmount, criteria.maxAmount);
    if (amountSegment != null) {
      detailSegments.add(amountSegment);
    }

    final rawCurrency = criteria.currencyCode?.trim();
    if (rawCurrency != null && rawCurrency.isNotEmpty) {
      final resolved = CurrencyRegistry.tryOf(rawCurrency);
      final currencyLabel = resolved != null
          ? '${resolved.displayName} (${resolved.code})'
          : CurrencyRegistry.normalizeCode(rawCurrency);
      detailSegments.add(currencyLabel);
    }

    if (criteria.isExpense != null) {
      detailSegments.add(criteria.isExpense! ? '支出' : '收入');
    }

    if (criteria.limit != null && criteria.limit! > 0) {
      detailSegments.add('最新 ${criteria.limit} 筆');
    }

    if (dateSegment != null && detailSegments.isNotEmpty) {
      return '$dateSegment 的${detailSegments.join('、')}';
    }
    if (dateSegment != null) {
      return dateSegment;
    }
    if (detailSegments.isNotEmpty) {
      return detailSegments.join('、');
    }
    return '所選範圍';
  }

  String? _formatDateSegment(DateTime? start, DateTime? end) {
    if (start == null && end == null) return null;
    if (start != null && end != null) {
      if (_isSameCalendarDay(start, end)) {
        return _formatDate(start);
      }
      return '${_formatDate(start)} ~ ${_formatDate(end)}';
    }
    if (start != null) {
      return '${_formatDate(start)} 起';
    }
    return '${_formatDate(end!)} 前';
  }

  String? _formatAmountSegment(num? min, num? max) {
    if (min == null && max == null) return null;
    if (min != null && max != null) {
      if (min == max) return '金額 \$${_formatNum(min)}';
      return '金額 \$${_formatNum(min)} ~ \$${_formatNum(max)}';
    }
    if (min != null) return '金額 \$${_formatNum(min)} 以上';
    return '金額 \$${_formatNum(max!)} 以下';
  }

  String _formatNum(num value) =>
      value == value.toInt() ? value.toInt().toString() : value.toString();

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatDate(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
}
