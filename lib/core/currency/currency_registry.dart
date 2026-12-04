import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_exceptions.dart';

/// 系統支援的 ISO 4217 幣別註冊表（單一事實來源）。
class CurrencyRegistry {
  CurrencyRegistry._();

  static const String defaultPrimaryCode = 'TWD';
  static const List<String> defaultEnabledCodes = ['TWD', 'JPY', 'USD'];

  static const List<Currency> supported = [
    Currency(code: 'TWD', symbol: 'NT\$', displayName: '新台幣', minorUnitDigits: 0),
    Currency(code: 'JPY', symbol: '¥', displayName: '日圓', minorUnitDigits: 0),
    Currency(code: 'USD', symbol: 'US\$', displayName: '美元', minorUnitDigits: 2),
    Currency(code: 'EUR', symbol: '€', displayName: '歐元', minorUnitDigits: 2),
    Currency(code: 'KRW', symbol: '₩', displayName: '韓元', minorUnitDigits: 0),
    Currency(code: 'GBP', symbol: '£', displayName: '英鎊', minorUnitDigits: 2),
    Currency(code: 'HKD', symbol: 'HK\$', displayName: '港幣', minorUnitDigits: 2),
    Currency(code: 'SGD', symbol: 'S\$', displayName: '新加坡幣', minorUnitDigits: 2),
    Currency(code: 'AUD', symbol: 'A\$', displayName: '澳幣', minorUnitDigits: 2),
    Currency(code: 'CNY', symbol: 'CN¥', displayName: '人民幣', minorUnitDigits: 2),
    Currency(code: 'THB', symbol: '฿', displayName: '泰銖', minorUnitDigits: 2),
  ];

  static final Map<String, Currency> _byCode = {
    for (final c in supported) c.code: c,
  };

  /// 正規化幣別代碼（去除空白並轉大寫）。
  static String normalizeCode(String code) => code.trim().toUpperCase();

  /// 是否為受支援的幣別代碼。
  static bool isSupported(String code) => _byCode.containsKey(normalizeCode(code));

  /// 取得指定代碼的 [Currency]；若未註冊則拋出 [UnsupportedCurrencyException]。
  static Currency of(String code) {
    final normalized = normalizeCode(code);
    final found = _byCode[normalized];
    if (found == null) {
      throw UnsupportedCurrencyException(code);
    }
    return found;
  }

  /// 嘗試取得 [Currency]，不合法或為空時回傳 `null`。
  static Currency? tryOf(String? code) {
    if (code == null) return null;
    final normalized = normalizeCode(code);
    return _byCode[normalized];
  }
}
