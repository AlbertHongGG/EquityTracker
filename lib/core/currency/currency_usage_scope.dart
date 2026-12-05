/// 幣別使用排行場景，決定不同操作入口的獨立統計與排序依據。
enum CurrencyUsageScope {
  /// 一般記帳與週期性交易（統計 `expense` 與 `income` 的 `currencyCode`）。
  bookkeeping,

  /// 換匯：換出幣別（統計 `exchange` 的 `currencyCode`）。
  exchangeFrom,

  /// 換匯：換入幣別（統計 `exchange` 的 `counterCurrencyCode`）。
  exchangeTo,
}
