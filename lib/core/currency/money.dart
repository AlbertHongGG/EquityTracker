import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_exceptions.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';

/// 不可變的強型別金額值物件，一律以最小貨幣單位整數（[minorUnits]）運算。
class Money implements Comparable<Money> {
  final int minorUnits;
  final String currencyCode;

  Money({
    required this.minorUnits,
    required String currencyCode,
  }) : currencyCode = CurrencyRegistry.of(currencyCode).code;

  /// 建立指定幣別的零元金額。
  factory Money.zero(String currencyCode) =>
      Money(minorUnits: 0, currencyCode: currencyCode);

  Currency get currency => CurrencyRegistry.of(currencyCode);

  /// 轉換為主單位浮點值（僅供匯率比例或圖表座標計算，禁止回存為金額）。
  double get majorUnits => minorUnits / currency.minorUnitsPerMajor;

  bool get isZero => minorUnits == 0;
  bool get isPositive => minorUnits > 0;
  bool get isNegative => minorUnits < 0;

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money(
      minorUnits: minorUnits + other.minorUnits,
      currencyCode: currencyCode,
    );
  }

  Money operator -(Money other) {
    _assertSameCurrency(other);
    return Money(
      minorUnits: minorUnits - other.minorUnits,
      currencyCode: currencyCode,
    );
  }

  Money negated() => Money(minorUnits: -minorUnits, currencyCode: currencyCode);

  Money abs() => minorUnits < 0 ? negated() : this;

  void _assertSameCurrency(Money other) {
    if (currencyCode != other.currencyCode) {
      throw CurrencyMismatchException(currencyCode, other.currencyCode);
    }
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Money &&
          runtimeType == other.runtimeType &&
          minorUnits == other.minorUnits &&
          currencyCode == other.currencyCode;

  @override
  int get hashCode => Object.hash(minorUnits, currencyCode);

  @override
  String toString() => '$currencyCode($minorUnits)';
}
