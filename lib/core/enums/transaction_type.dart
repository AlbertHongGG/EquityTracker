enum TransactionType {
  income,
  expense,
  exchange;

  bool get isIncome => this == TransactionType.income;
  bool get isExpense => this == TransactionType.expense;
  bool get isExchange => this == TransactionType.exchange;
}
