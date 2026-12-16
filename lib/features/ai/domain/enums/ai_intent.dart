enum AIIntent {
  /// 新增支出或收入記帳
  addTransaction('add_transaction'),

  /// 矯正發票類別 (將發票項目的類別批次修正為真實類別)
  reclassifyReceipts('reclassify_receipts'),

  /// 修正發票營業人名稱 (依據營業人、統編、地址批次判別真實店名)
  normalizeReceiptTitles('normalize_receipt_titles'),

  /// 刪除特定範圍區塊的記帳項目
  deleteTransactions('delete_transactions'),

  /// 查詢與分析帳本消費紀錄、頻率與首末次時間
  queryLedger('query_ledger'),

  /// 依條件精準或批次修改既有帳務紀錄（名稱、金額、類別、備註、日期）
  modifyTransactions('modify_transactions'),

  /// 目前尚未支援的意圖或通用閒聊
  unsupported('unsupported');

  /// 與 LLM 結構化輸出協定完全對齊之唯一識別碼 (Contract SSOT)
  final String wireName;

  const AIIntent(this.wireName);

  /// 嚴格依據協定契約反序列化，若非約定之標識則拒絕猜測並安全歸類為 unsupported
  static AIIntent fromString(String? raw) {
    if (raw == null) return AIIntent.unsupported;
    final normalized = raw.trim().toLowerCase();
    for (final intent in AIIntent.values) {
      if (intent.wireName == normalized) {
        return intent;
      }
    }
    return AIIntent.unsupported;
  }
}
