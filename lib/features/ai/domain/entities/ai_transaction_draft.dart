class AITransactionDraft {
  final String? item;
  final num? price;
  final String? currency;
  final String? store;
  final String? locationClue;
  final int? qty;
  final String? categoryId;
  final String? date;
  final bool isExpense;

  // 換匯專用欄位（僅當 isExchange == true 時使用）
  final bool isExchange;
  final String? fromCurrency;
  final num? fromAmount;
  final String? toCurrency;
  final num? toAmount;

  const AITransactionDraft({
    this.item,
    this.price,
    this.currency,
    this.store,
    this.locationClue,
    this.qty,
    this.categoryId,
    this.date,
    this.isExpense = true,
    this.isExchange = false,
    this.fromCurrency,
    this.fromAmount,
    this.toCurrency,
    this.toAmount,
  });

  factory AITransactionDraft.fromMap(Map<String, dynamic> map) {
    final rawIsExpense = map['isExpense'] ?? map['is_expense'];
    final rawIsExchange = map['isExchange'] ?? map['is_exchange'];
    return AITransactionDraft(
      item: map['item'] as String?,
      price: map['price'] as num?,
      currency: map['currency'] as String?,
      store: map['store'] as String?,
      locationClue: map['locationClue'] as String?,
      qty: (map['qty'] as num?)?.toInt(),
      categoryId: map['categoryId'] as String?,
      date: map['date'] as String?,
      isExpense: rawIsExpense is bool ? rawIsExpense : true,
      isExchange: rawIsExchange is bool ? rawIsExchange : false,
      fromCurrency: map['fromCurrency'] as String?,
      fromAmount: map['fromAmount'] as num?,
      toCurrency: map['toCurrency'] as String?,
      toAmount: map['toAmount'] as num?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'item': item,
      'price': price,
      'currency': currency,
      'store': store,
      'locationClue': locationClue,
      'qty': qty,
      'categoryId': categoryId,
      'date': date,
      'isExpense': isExpense,
      'isExchange': isExchange,
      'fromCurrency': fromCurrency,
      'fromAmount': fromAmount,
      'toCurrency': toCurrency,
      'toAmount': toAmount,
    };
  }

  AITransactionDraft copyWith({
    String? item,
    num? price,
    String? currency,
    String? store,
    String? locationClue,
    int? qty,
    String? categoryId,
    String? date,
    bool? isExpense,
    bool? isExchange,
    String? fromCurrency,
    num? fromAmount,
    String? toCurrency,
    num? toAmount,
  }) {
    return AITransactionDraft(
      item: item ?? this.item,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      store: store ?? this.store,
      locationClue: locationClue ?? this.locationClue,
      qty: qty ?? this.qty,
      categoryId: categoryId ?? this.categoryId,
      date: date ?? this.date,
      isExpense: isExpense ?? this.isExpense,
      isExchange: isExchange ?? this.isExchange,
      fromCurrency: fromCurrency ?? this.fromCurrency,
      fromAmount: fromAmount ?? this.fromAmount,
      toCurrency: toCurrency ?? this.toCurrency,
      toAmount: toAmount ?? this.toAmount,
    );
  }

  @override
  String toString() =>
      'AITransactionDraft(item: $item, price: $price, currency: $currency, isExchange: $isExchange, date: $date, categoryId: $categoryId)';
}
