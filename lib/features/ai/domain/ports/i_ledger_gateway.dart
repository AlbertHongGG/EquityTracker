import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// AI 模組與外部記帳/分類系統互動的抽象手腳契約 (Port)
///
/// 遵循依賴反轉原則 (DIP)，AI 模組僅透過此介面存取與修改資料，
/// 絕不直接依賴任何具體 Repository、Notifier 或 SQLite 實作。
abstract interface class ILedgerGateway {
  /// 取得目前系統啟用的分類清單
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense});

  /// 依名稱搜尋分類 (例如尋找「發票」或「其他」)
  Future<AICategoryRef?> findCategoryByName(String name, {bool? isExpense});

  /// 依結構化查詢條件撈取符合範圍的交易摘要
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  );

  /// 依帳本問答查詢計畫撈取符合條件之交易摘要（自動排除換匯與套用筆數上限）
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  });

  /// 批次建立新交易並儲存，回傳可供 UI 渲染展示的 ViewItem
  Future<List<AITransactionViewItem>> createTransactions(List<AITransactionDraft> drafts);

  /// 批次更新特定交易的 categoryId (具原子性，並自動觸發同步機制)
  Future<void> batchUpdateCategories(Map<int, String> txIdToNewCategoryId);

  /// 批次更新特定交易的 title (具原子性，並自動觸發同步機制)
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle);

  /// 批次局部更新多筆交易之任意欄位組合 (具原子性，並自動觸發同步與畫面刷新)
  Future<void> batchUpdateTransactions(List<AITransactionUpdate> updates);

  /// 批次刪除指定交易 IDs (具原子性，依 Notion 同步設定自動處理軟/硬刪除並觸發刷新)
  Future<void> batchDeleteTransactions(List<int> transactionIds);
}
