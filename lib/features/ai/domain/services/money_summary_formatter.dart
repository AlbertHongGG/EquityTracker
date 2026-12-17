import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 依幣別分組加總並格式化為人類可讀的總計字串（例：`NT$1,200、¥3,000`）。
String formatGroupedMoneyTotals(List<AITransactionSummary> items) {
  if (items.isEmpty) return '0';
  final totals = <String, Money>{};
  for (final item in items) {
    final code = item.money.currencyCode;
    final prev = totals[code] ?? Money.zero(code);
    totals[code] = prev + item.money;
  }
  return totals.values.map(CurrencyFormatter.format).join('、');
}
