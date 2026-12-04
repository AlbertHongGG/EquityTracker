import 'package:equity_tracker/core/currency/money.dart';

/// 換匯交易的換入明細值物件（雙邊金額必填且須為正數）。
class ExchangeDetail {
  final Money received;

  ExchangeDetail({required this.received}) {
    if (!received.isPositive) {
      throw ArgumentError.value(
        received.minorUnits,
        'received.minorUnits',
        'Exchange received amount must be positive',
      );
    }
  }

  /// 1 單位換出幣別可換得多少換入幣別（例：`1 TWD = 4.7500 JPY`）。
  double ratePerSpentUnit(Money spent) {
    if (!spent.isPositive) {
      throw ArgumentError.value(
        spent.minorUnits,
        'spent.minorUnits',
        'Spent amount must be positive to compute rate',
      );
    }
    return received.majorUnits / spent.majorUnits;
  }

  /// 1 單位換入幣別需要多少換出幣別（例：`1 JPY = 0.2105 TWD`）。
  double ratePerReceivedUnit(Money spent) {
    if (!spent.isPositive) {
      throw ArgumentError.value(
        spent.minorUnits,
        'spent.minorUnits',
        'Spent amount must be positive to compute rate',
      );
    }
    return spent.majorUnits / received.majorUnits;
  }

  /// 格式化即時報價字串（例：`1 JPY = 0.2105 TWD` 或反轉 `1 TWD = 4.7500 JPY`）。
  String formatQuote(Money spent, {bool inverse = false}) {
    final rate = inverse ? ratePerSpentUnit(spent) : ratePerReceivedUnit(spent);
    final baseCode = inverse ? spent.currencyCode : received.currencyCode;
    final quoteCode = inverse ? received.currencyCode : spent.currencyCode;
    return '1 $baseCode = ${rate.toStringAsFixed(4)} $quoteCode';
  }

  ExchangeDetail copyWith({Money? received}) {
    return ExchangeDetail(received: received ?? this.received);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExchangeDetail &&
          runtimeType == other.runtimeType &&
          received == other.received;

  @override
  int get hashCode => received.hashCode;
}
