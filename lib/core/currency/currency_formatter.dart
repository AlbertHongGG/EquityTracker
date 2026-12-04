import 'package:intl/intl.dart';
import 'package:equity_tracker/core/currency/money.dart';

/// 統一的強型別金額格式化工具。
class CurrencyFormatter {
  CurrencyFormatter._();

  /// 格式化金額（含幣別符號與千分位，例：`NT$1,200`、`-NT$1,200`、`US$12.50`）。
  static String format(Money money) {
    final currency = money.currency;
    final formatter = NumberFormat.currency(
      symbol: currency.symbol,
      decimalDigits: currency.minorUnitDigits,
    );
    return formatter.format(money.majorUnits);
  }

  /// 格式化帶明確正負號的金額（例：`+NT$1,200`、`-$12.50`）。
  static String formatSigned(Money money, {required bool isPositive}) {
    final absFormatted = format(money.abs());
    return '${isPositive ? '+' : '-'}$absFormatted';
  }

  /// 僅格式化數字本身（不含幣別符號，例：`1,200`、`12.50`）。
  static String formatPlainNumber(Money money) {
    final digits = money.currency.minorUnitDigits;
    final formatter = NumberFormat.decimalPatternDigits(decimalDigits: digits);
    return formatter.format(money.majorUnits);
  }

  /// 轉成編輯輸入框初始純數字字串（不含千分位逗號與多餘尾零，例：`1200`、`12.5`、`12.50`）。
  static String toEditableText(Money money) {
    final digits = money.currency.minorUnitDigits;
    if (digits == 0) {
      return money.minorUnits.toString();
    }
    final isNeg = money.minorUnits < 0;
    final absMinor = money.minorUnits.abs();
    final factor = money.currency.minorUnitsPerMajor;
    final intPart = absMinor ~/ factor;
    final fracPart = (absMinor % factor).toString().padLeft(digits, '0');
    final trimmedFrac = fracPart.replaceFirst(RegExp(r'0+$'), '');
    final prefix = isNeg ? '-' : '';
    if (trimmedFrac.isEmpty) {
      return '$prefix$intPart';
    }
    return '$prefix$intPart.$trimmedFrac';
  }
}
