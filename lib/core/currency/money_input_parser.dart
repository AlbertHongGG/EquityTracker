import 'package:equity_tracker/core/currency/currency_exceptions.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';

/// 純字串小數位移金額解析器（完全避免 double 乘法帶來的浮點精度誤差）。
class MoneyInputParser {
  MoneyInputParser._();

  static final RegExp _numericPattern = RegExp(r'^([+-])?(\d+)(?:\.(\d*))?$');

  /// 解析使用者輸入字串為 [Money]。格式或小數位數不合法時拋出 [InvalidMoneyFormatException]。
  static Money parse(String rawInput, String currencyCode) {
    final currency = CurrencyRegistry.of(currencyCode);
    final sanitized = rawInput.trim().replaceAll(',', '');
    if (sanitized.isEmpty) {
      throw InvalidMoneyFormatException(
        rawInput: rawInput,
        currencyCode: currency.code,
        reason: 'Empty input',
      );
    }

    final match = _numericPattern.firstMatch(sanitized);
    if (match == null) {
      throw InvalidMoneyFormatException(
        rawInput: rawInput,
        currencyCode: currency.code,
        reason: 'Invalid numeric format',
      );
    }

    final sign = match.group(1) == '-' ? -1 : 1;
    final intPartStr = match.group(2)!;
    final fracPartStr = match.group(3) ?? '';

    final digits = currency.minorUnitDigits;
    if (fracPartStr.length > digits) {
      throw InvalidMoneyFormatException(
        rawInput: rawInput,
        currencyCode: currency.code,
        reason: digits == 0
            ? 'Currency ${currency.code} does not support decimal places'
            : 'Exceeded max $digits decimal places',
      );
    }

    final paddedFrac = fracPartStr.padRight(digits, '0');
    final combinedStr = '$intPartStr$paddedFrac';
    final combinedInt = int.tryParse(combinedStr);
    if (combinedInt == null) {
      throw InvalidMoneyFormatException(
        rawInput: rawInput,
        currencyCode: currency.code,
        reason: 'Amount out of range',
      );
    }

    return Money(
      minorUnits: sign * combinedInt,
      currencyCode: currency.code,
    );
  }

  /// 安全解析，失敗時回傳 `null`。
  static Money? tryParse(String rawInput, String currencyCode) {
    try {
      return parse(rawInput, currencyCode);
    } catch (_) {
      return null;
    }
  }

  /// 將主單位數值（例如 JSON 傳來的 `12.5` 或 `1080`）安全轉為 [Money]。
  /// 若小數位數超過幣別定義（如浮點雜訊），則依幣別小數位四捨五入字串表示後精確解析。
  static Money fromMajorNum(num value, String currencyCode) {
    final currency = CurrencyRegistry.of(currencyCode);
    final fixedStr = value.toStringAsFixed(currency.minorUnitDigits);
    return parse(fixedStr, currency.code);
  }
}
