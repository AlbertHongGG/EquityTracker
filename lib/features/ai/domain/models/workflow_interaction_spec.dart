import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

/// 依幣別分組加總並格式化為人類可讀的總計字串（例：`NT$1,200、¥3,000`）。
String formatGroupedMoneyTotals(List<AITransactionSummary> items) {
  if (items.isEmpty) return '0';
  final totals = <String, Money>{};
  for (final item in items) {
    final code = item.money.currencyCode;
    final prev = totals[code] ?? Money.zero(code);
    totals[code] = prev + item.money;
  }
  return totals.values.map(CurrencyFormatter.format).join('、');
}

/// 互動卡片觸發之結構化動作提交 (Value Object)
///
/// 明確分離「送交工作流的協定值 [payload]」與「是否需於對話流顯示使用者回顯 [displayEchoText]」：
/// - [WorkflowActionSelection.silent]：靜默命令（確認／取消等按鈕），不產生使用者對話氣泡。
/// - [WorkflowActionSelection.echo]：具自然語言回顯之選項（單選店家／品項消歧義）。
class WorkflowActionSelection {
  final String payload;
  final String? displayEchoText;

  const WorkflowActionSelection({
    required this.payload,
    this.displayEchoText,
  });

  const WorkflowActionSelection.silent(this.payload) : displayEchoText = null;

  const WorkflowActionSelection.echo(this.payload, {String? label})
      : displayEchoText = label ?? payload;

  bool get isSilent => displayEchoText == null;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WorkflowActionSelection &&
        other.payload == payload &&
        other.displayEchoText == displayEchoText;
  }

  @override
  int get hashCode => Object.hash(payload, displayEchoText);
}

/// 工作流掛起時的標準互動規格契約 (Sealed class)
sealed class WorkflowInteractionSpec {
  const WorkflowInteractionSpec();
}

/// 選項單選卡片的語意類型（供 Presentation 選擇合適圖示）
enum OptionSelectionKind { store, queryFilter }

/// 選項單選卡片規格（例如：店家選擇、帳本問答消歧義）
final class OptionSelectionSpec extends WorkflowInteractionSpec {
  final String message;
  final List<String> options;
  final OptionSelectionKind kind;

  const OptionSelectionSpec({
    required this.message,
    required this.options,
    this.kind = OptionSelectionKind.store,
  });
}

/// 自由文字補充等待狀態規格（問題本身由單一 AI 對話氣泡呈現，此處僅作為輸入區精簡狀態條標記）
final class TextClarificationSpec extends WorkflowInteractionSpec {
  final String hint;

  const TextClarificationSpec({
    this.hint = '等待您補充說明',
  });
}

/// 高風險破壞性操作確認規格（例如：範圍批次刪除記帳項目）
final class DestructiveConfirmationSpec extends WorkflowInteractionSpec {
  final String title;
  final String scopeSummary;
  final int affectedCount;
  final String totalAmountSummary;
  final List<AITransactionSummary> previewItems;
  final String confirmLabel;
  final String confirmPayload;
  final String cancelLabel;
  final String cancelPayload;

  const DestructiveConfirmationSpec({
    required this.title,
    required this.scopeSummary,
    required this.affectedCount,
    required this.totalAmountSummary,
    required this.previewItems,
    required this.confirmLabel,
    required this.confirmPayload,
    required this.cancelLabel,
    required this.cancelPayload,
  });
}

/// 帳務修改前之 Before → After 差異預覽確認規格
final class ModificationConfirmationSpec extends WorkflowInteractionSpec {
  final String title;
  final String scopeSummary;
  final List<TransactionModificationProposal> proposals;
  final String confirmLabel;
  final String confirmPayload;
  final String cancelLabel;
  final String cancelPayload;

  const ModificationConfirmationSpec({
    required this.title,
    required this.scopeSummary,
    required this.proposals,
    required this.confirmLabel,
    required this.confirmPayload,
    required this.cancelLabel,
    required this.cancelPayload,
  });
}
