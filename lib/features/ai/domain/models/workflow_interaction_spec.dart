import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 工作流掛起時的標準互動規格契約 (Sealed class)
///
/// 遵循依賴反轉原則 (DIP) 與開放封閉原則 (OCP)：
/// Presentation 層（如 ActionPromptCards）僅依賴此 Domain 規格進行窮盡式渲染，
/// 完全不需耦合任何具體 Workflow 內部的 SuspendedState 實作。
sealed class WorkflowInteractionSpec {
  const WorkflowInteractionSpec();
}

/// 選項單選卡片規格（例如：店家選擇）
final class OptionSelectionSpec extends WorkflowInteractionSpec {
  final String message;
  final List<String> options;

  const OptionSelectionSpec({
    required this.message,
    required this.options,
  });
}

/// 自由文字補充詢問規格（例如：欄位修正、補充刪除範圍）
final class TextClarificationSpec extends WorkflowInteractionSpec {
  final String question;

  const TextClarificationSpec({
    required this.question,
  });
}

/// 高風險破壞性操作確認規格（例如：範圍批次刪除記帳項目）
final class DestructiveConfirmationSpec extends WorkflowInteractionSpec {
  /// 精簡單行主標題（例如：「確認刪除項目」）
  final String title;

  /// 獨立呈現的範圍摘要標籤（例如：「2026/11/01 ~ 2026/11/30 的包含「超商」」）
  final String scopeSummary;

  /// 受影響項目總筆數
  final int affectedCount;

  /// 受影響項目總金額
  final int totalAmount;

  /// 預覽清單（UI 可依需要截斷顯示前 N 筆）
  final List<AITransactionSummary> previewItems;

  /// 確認按鈕顯示文字與點擊回傳之確定性指令
  final String confirmLabel;
  final String confirmPayload;

  /// 取消按鈕顯示文字與點擊回傳之確定性指令
  final String cancelLabel;
  final String cancelPayload;

  const DestructiveConfirmationSpec({
    required this.title,
    required this.scopeSummary,
    required this.affectedCount,
    required this.totalAmount,
    required this.previewItems,
    required this.confirmLabel,
    required this.confirmPayload,
    required this.cancelLabel,
    required this.cancelPayload,
  });
}
