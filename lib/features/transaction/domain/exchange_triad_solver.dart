import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';

/// 換匯三向輸入欄位。
enum ExchangeInputField {
  spent,
  received,
  rate,
}

/// 不可變的換匯三向輸入狀態（單一事實來源）。
class ExchangeTriadState {
  final String spentText;
  final String receivedText;
  final String rateText;

  /// 使用者最近手動編輯的欄位佇列（最多 2 個），決定哪 1 個欄位由系統自動推算。
  final List<ExchangeInputField> anchors;

  /// 目前由雙錨點自動推算出的欄位（若未湊滿兩有效錨點則為 `null`）。
  final ExchangeInputField? derivedField;

  const ExchangeTriadState({
    this.spentText = '',
    this.receivedText = '',
    this.rateText = '',
    this.anchors = const [],
    this.derivedField,
  });

  const ExchangeTriadState.empty()
      : spentText = '',
        receivedText = '',
        rateText = '',
        anchors = const [],
        derivedField = null;

  bool isAnchored(ExchangeInputField field) => anchors.contains(field);
  bool isDerived(ExchangeInputField field) => derivedField == field;

  String textFor(ExchangeInputField field) {
    switch (field) {
      case ExchangeInputField.spent:
        return spentText;
      case ExchangeInputField.received:
        return receivedText;
      case ExchangeInputField.rate:
        return rateText;
    }
  }

  ExchangeTriadState copyWith({
    String? spentText,
    String? receivedText,
    String? rateText,
    List<ExchangeInputField>? anchors,
    ExchangeInputField? derivedField,
    bool clearDerivedField = false,
  }) {
    return ExchangeTriadState(
      spentText: spentText ?? this.spentText,
      receivedText: receivedText ?? this.receivedText,
      rateText: rateText ?? this.rateText,
      anchors: anchors ?? this.anchors,
      derivedField:
          clearDerivedField ? null : (derivedField ?? this.derivedField),
    );
  }
}

/// 純領域三向換匯求解器：任填 `spent`、`received`、`rate` 其中兩項，自動無迴圈推算第三項。
///
/// 固定匯率定義：`rate = spent / received`（即 1 單位換入幣別 = `rate` 單位換出幣別）。
class ExchangeTriadSolver {
  const ExchangeTriadSolver._();

  static ExchangeTriadState fromInitialAmounts({
    Money? spent,
    Money? received,
  }) {
    if (spent == null ||
        received == null ||
        !spent.isPositive ||
        !received.isPositive) {
      return const ExchangeTriadState.empty();
    }
    final rate = spent.majorUnits / received.majorUnits;
    return ExchangeTriadState(
      spentText: CurrencyFormatter.toEditableText(spent),
      receivedText: CurrencyFormatter.toEditableText(received),
      rateText: formatRate(rate),
      anchors: const [ExchangeInputField.spent, ExchangeInputField.received],
      derivedField: ExchangeInputField.rate,
    );
  }

  static String formatRate(double rate) => rate.toStringAsFixed(4);

  static ExchangeTriadState onFieldEdited(
    ExchangeTriadState current, {
    required ExchangeInputField field,
    required String rawText,
    required Currency fromCurrency,
    required Currency toCurrency,
  }) {
    final trimmed = rawText.trim();
    var spentText = field == ExchangeInputField.spent ? trimmed : current.spentText;
    var receivedText =
        field == ExchangeInputField.received ? trimmed : current.receivedText;
    var rateText = field == ExchangeInputField.rate ? trimmed : current.rateText;

    final isPositive = _isValidPositive(
      field: field,
      text: trimmed,
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
    );

    final nextAnchors = List<ExchangeInputField>.from(current.anchors)
      ..remove(field);

    if (isPositive) {
      nextAnchors.add(field);
      if (nextAnchors.length > 2) {
        nextAnchors.removeAt(0);
      }
    } else {
      // 清空其中一個錨點時，一併清除先前的推導欄位以避免殘留過期數值
      final prevDerived = current.derivedField;
      if (prevDerived != null && prevDerived != field) {
        if (prevDerived == ExchangeInputField.spent) spentText = '';
        if (prevDerived == ExchangeInputField.received) receivedText = '';
        if (prevDerived == ExchangeInputField.rate) rateText = '';
      }
      return ExchangeTriadState(
        spentText: spentText,
        receivedText: receivedText,
        rateText: rateText,
        anchors: List.unmodifiable(nextAnchors),
        derivedField: null,
      );
    }

    return _solve(
      spentText: spentText,
      receivedText: receivedText,
      rateText: rateText,
      anchors: nextAnchors,
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
    );
  }

  static ExchangeTriadState onCurrenciesSwapped(
    ExchangeTriadState current, {
    required Currency newFromCurrency,
    required Currency newToCurrency,
  }) {
    final swappedAnchors = current.anchors.map((f) {
      if (f == ExchangeInputField.spent) return ExchangeInputField.received;
      if (f == ExchangeInputField.received) return ExchangeInputField.spent;
      return f;
    }).toList();

    final parsedRate = _tryParsePositiveDouble(current.rateText);
    final invertedRateText =
        parsedRate != null ? formatRate(1.0 / parsedRate) : current.rateText;

    return _solve(
      spentText: _normalizeDecimals(current.receivedText, newFromCurrency),
      receivedText: _normalizeDecimals(current.spentText, newToCurrency),
      rateText: invertedRateText,
      anchors: swappedAnchors,
      fromCurrency: newFromCurrency,
      toCurrency: newToCurrency,
    );
  }

  static ExchangeTriadState onCurrenciesChanged(
    ExchangeTriadState current, {
    required Currency fromCurrency,
    required Currency toCurrency,
  }) {
    final normalizedSpent = _normalizeDecimals(current.spentText, fromCurrency);
    final normalizedReceived =
        _normalizeDecimals(current.receivedText, toCurrency);

    return _solve(
      spentText: normalizedSpent,
      receivedText: normalizedReceived,
      rateText: current.rateText,
      anchors: current.anchors,
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
    );
  }

  static ExchangeTriadState _solve({
    required String spentText,
    required String receivedText,
    required String rateText,
    required List<ExchangeInputField> anchors,
    required Currency fromCurrency,
    required Currency toCurrency,
  }) {
    // 僅保留目前仍為有效正數的錨點
    final validAnchors = anchors
        .where(
          (f) => _isValidPositive(
            field: f,
            text: f == ExchangeInputField.spent
                ? spentText
                : (f == ExchangeInputField.received ? receivedText : rateText),
            fromCurrency: fromCurrency,
            toCurrency: toCurrency,
          ),
        )
        .toList();

    if (validAnchors.length < 2) {
      return ExchangeTriadState(
        spentText: spentText,
        receivedText: receivedText,
        rateText: rateText,
        anchors: List.unmodifiable(validAnchors),
        derivedField: null,
      );
    }

    final target = ExchangeInputField.values.firstWhere(
      (f) => !validAnchors.contains(f),
    );

    switch (target) {
      case ExchangeInputField.rate:
        final spent = MoneyInputParser.tryParse(spentText, fromCurrency.code);
        final received =
            MoneyInputParser.tryParse(receivedText, toCurrency.code);
        if (spent == null ||
            received == null ||
            !spent.isPositive ||
            !received.isPositive) {
          return ExchangeTriadState(
            spentText: spentText,
            receivedText: receivedText,
            rateText: '',
            anchors: List.unmodifiable(validAnchors),
            derivedField: null,
          );
        }
        final rate = spent.majorUnits / received.majorUnits;
        return ExchangeTriadState(
          spentText: spentText,
          receivedText: receivedText,
          rateText: formatRate(rate),
          anchors: List.unmodifiable(validAnchors),
          derivedField: ExchangeInputField.rate,
        );

      case ExchangeInputField.received:
        final spent = MoneyInputParser.tryParse(spentText, fromCurrency.code);
        final rate = _tryParsePositiveDouble(rateText);
        if (spent == null || !spent.isPositive || rate == null) {
          return ExchangeTriadState(
            spentText: spentText,
            receivedText: '',
            rateText: rateText,
            anchors: List.unmodifiable(validAnchors),
            derivedField: null,
          );
        }
        final receivedMajor = spent.majorUnits / rate;
        final receivedMinor =
            (receivedMajor * toCurrency.minorUnitsPerMajor).round();
        final derivedText = receivedMinor <= 0
            ? '0'
            : CurrencyFormatter.toEditableText(
                Money(minorUnits: receivedMinor, currencyCode: toCurrency.code),
              );
        return ExchangeTriadState(
          spentText: spentText,
          receivedText: derivedText,
          rateText: rateText,
          anchors: List.unmodifiable(validAnchors),
          derivedField: ExchangeInputField.received,
        );

      case ExchangeInputField.spent:
        final received =
            MoneyInputParser.tryParse(receivedText, toCurrency.code);
        final rate = _tryParsePositiveDouble(rateText);
        if (received == null || !received.isPositive || rate == null) {
          return ExchangeTriadState(
            spentText: '',
            receivedText: receivedText,
            rateText: rateText,
            anchors: List.unmodifiable(validAnchors),
            derivedField: null,
          );
        }
        final spentMajor = received.majorUnits * rate;
        final spentMinor =
            (spentMajor * fromCurrency.minorUnitsPerMajor).round();
        final derivedText = spentMinor <= 0
            ? '0'
            : CurrencyFormatter.toEditableText(
                Money(minorUnits: spentMinor, currencyCode: fromCurrency.code),
              );
        return ExchangeTriadState(
          spentText: derivedText,
          receivedText: receivedText,
          rateText: rateText,
          anchors: List.unmodifiable(validAnchors),
          derivedField: ExchangeInputField.spent,
        );
    }
  }

  static bool _isValidPositive({
    required ExchangeInputField field,
    required String text,
    required Currency fromCurrency,
    required Currency toCurrency,
  }) {
    if (text.isEmpty) return false;
    switch (field) {
      case ExchangeInputField.spent:
        final parsed = MoneyInputParser.tryParse(text, fromCurrency.code);
        return parsed != null && parsed.isPositive;
      case ExchangeInputField.received:
        final parsed = MoneyInputParser.tryParse(text, toCurrency.code);
        return parsed != null && parsed.isPositive;
      case ExchangeInputField.rate:
        return _tryParsePositiveDouble(text) != null;
    }
  }

  static double? _tryParsePositiveDouble(String text) {
    final v = double.tryParse(text);
    if (v == null || v.isNaN || v.isInfinite || v <= 0) return null;
    return v;
  }

  static String _normalizeDecimals(String text, Currency currency) {
    if (text.isEmpty) return text;
    if (currency.minorUnitDigits == 0 && text.contains('.')) {
      final parsed = double.tryParse(text);
      if (parsed != null) return parsed.round().toString();
    }
    return text;
  }
}
