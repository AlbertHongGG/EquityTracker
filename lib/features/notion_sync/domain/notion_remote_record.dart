import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 遠端 Notion 交易紀錄快照，附帶最後編輯時間與 Schema 欄位缺漏標記。
class NotionRemoteRecord {
  final TransactionModel transaction;
  final DateTime? lastEditedTime;
  final bool hasSchemaGaps;

  const NotionRemoteRecord({
    required this.transaction,
    this.lastEditedTime,
    this.hasSchemaGaps = false,
  });
}
