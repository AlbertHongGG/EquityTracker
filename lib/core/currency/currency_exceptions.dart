/// 不支援的 ISO 4217 幣別代碼例外。
class UnsupportedCurrencyException implements Exception {
  final String currencyCode;

  const UnsupportedCurrencyException(this.currencyCode);

  @override
  String toString() => 'UnsupportedCurrencyException: Unsupported currency "$currencyCode"';
}

/// 異幣別直接進行加減或比較運算時拋出的領域例外。
class CurrencyMismatchException implements Exception {
  final String expectedCode;
  final String actualCode;

  const CurrencyMismatchException(this.expectedCode, this.actualCode);

  @override
  String toString() =>
      'CurrencyMismatchException: Cannot operate on "$expectedCode" and "$actualCode"';
}

/// 金額字串格式或小數位數不合法時拋出的例外。
class InvalidMoneyFormatException implements Exception {
  final String rawInput;
  final String currencyCode;
  final String reason;

  const InvalidMoneyFormatException({
    required this.rawInput,
    required this.currencyCode,
    required this.reason,
  });

  @override
  String toString() =>
      'InvalidMoneyFormatException($currencyCode, "$rawInput"): $reason';
}
