/// 不可變的 ISO 4217 幣別定義值物件。
class Currency {
  /// ISO 4217 三碼大寫代碼（如 `TWD`、`JPY`、`USD`）。
  final String code;

  /// UI 顯示用幣別符號（如 `NT$`、`¥`、`US$`）。
  final String symbol;

  /// 幣別名稱（如 `新台幣`、`日圓`）。
  final String displayName;

  /// 最小貨幣單位小數位數（例如 `TWD`/`JPY` 為 `0`，`USD`/`EUR` 為 `2`）。
  final int minorUnitDigits;

  const Currency({
    required this.code,
    required this.symbol,
    required this.displayName,
    required this.minorUnitDigits,
  }) : assert(minorUnitDigits >= 0 && minorUnitDigits <= 4);

  /// 1 主單位對應多少最小單位（`10^minorUnitDigits`）。
  int get minorUnitsPerMajor {
    var factor = 1;
    for (var i = 0; i < minorUnitDigits; i++) {
      factor *= 10;
    }
    return factor;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Currency && runtimeType == other.runtimeType && code == other.code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => '$code ($symbol)';
}
