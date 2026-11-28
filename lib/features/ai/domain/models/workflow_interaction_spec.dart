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
  /// 呈現給使用者的主確認標題（例如：「確認刪除(範圍)的項目嗎?」）
  final String confirmationMessage;

  /// 受影響項目總筆數
  final int affectedCount;

  /// 受影響項目總金額
  final int totalAmount;

  /// 預覽清單（UI 可依需要截斷顯示前 N 筆）
  final List<AITransactionSummary> previewItems;

  /// 補充引導提示（例如：引導使用者可直接輸入文字修改範圍）
  final String? revisionHint;

  /// 確認按鈕顯示文字與點擊回傳之確定性指令
  final String confirmLabel;
  final String confirmPayload;

  /// 取消按鈕顯示文字與點擊回傳之確定性指令
  final String cancelLabel;
  final String cancelPayload;

  const DestructiveConfirmationSpec({
    required this.confirmationMessage,
    required this.affectedCount,
    required this.totalAmount,
    required this.previewItems,
    this.revisionHint,
    required this.confirmLabel,
    required this.confirmPayload,
    required this.cancelLabel,
    required this.cancelPayload,
  });
}
