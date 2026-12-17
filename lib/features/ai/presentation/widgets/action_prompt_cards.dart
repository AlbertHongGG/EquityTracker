import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_confirmation_card_shell.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_result_card_shell.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/transaction_modification_diff_row.dart';

class ActionPromptCards extends StatelessWidget {
  final WorkflowSuspendedState suspendedState;
  final bool isDark;
  final void Function(WorkflowActionSelection action) onActionSelected;
  final VoidCallback? onCancel;

  const ActionPromptCards({
    super.key,
    required this.suspendedState,
    required this.isDark,
    required this.onActionSelected,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return switch (suspendedState.interactionSpec) {
      OptionSelectionSpec(:final message, :final options, :final kind) =>
        _buildOptionSelectionCard(context, message, options, kind),
      TextClarificationSpec() => const SizedBox.shrink(),
      DestructiveConfirmationSpec spec => _buildDestructiveConfirmationCard(
          spec,
        ),
      ModificationConfirmationSpec spec => _buildModificationConfirmationCard(
          context,
          spec,
        ),
    };
  }

  Widget _buildOptionSelectionCard(
    BuildContext context,
    String message,
    List<String> options,
    OptionSelectionKind kind,
  ) {
    final iconData = switch (kind) {
      OptionSelectionKind.store => Icons.storefront_rounded,
      OptionSelectionKind.queryFilter => Icons.filter_list_rounded,
    };
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).primaryColor.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).primaryColor.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  iconData,
                  size: 16,
                  color: Theme.of(context).primaryColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              if (onCancel != null)
                TextButton(
                  onPressed: onCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: isDark ? Colors.white54 : Colors.black45,
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('取消', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          if (options.isNotEmpty) ...[
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: options.map((option) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ActionChip(
                      label: Text(option),
                      labelStyle: TextStyle(
                        color: Theme.of(context).primaryColor,
                        fontWeight: FontWeight.w500,
                      ),
                      backgroundColor: Theme.of(
                        context,
                      ).primaryColor.withValues(alpha: 0.1),
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      onPressed: () => onActionSelected(
                        WorkflowActionSelection.echo(option),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDestructiveConfirmationCard(DestructiveConfirmationSpec spec) {
    const dangerColor = Colors.redAccent;

    return AiConfirmationCardShell(
      accentColor: dangerColor,
      icon: Icons.delete_sweep_rounded,
      title: spec.title,
      trailingHeader: Text(
        '${spec.affectedCount} 筆 · ${spec.totalAmountSummary}',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontFamily: 'Outfit',
          color: dangerColor.withValues(alpha: 0.9),
        ),
      ),
      scopeSummary: spec.scopeSummary,
      previewChild: spec.previewItems.isEmpty
          ? null
          : AiExpandableList<AITransactionSummary>(
              items: spec.previewItems,
              isDark: isDark,
              accentColor: dangerColor,
              itemBuilder: (context, item) {
                final dateStr =
                    '${item.date.month}/${item.date.day.toString().padLeft(2, '0')}';
                final trimmedNote = item.note?.trim() ?? '';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Text(
                        dateStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title.isNotEmpty ? item.title : '未命名',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            if (trimmedNote.isNotEmpty)
                              Text(
                                trimmedNote,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color:
                                      isDark ? Colors.white54 : Colors.black45,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CurrencyFormatter.format(item.money),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Outfit',
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      confirmIcon: Icons.delete_forever_rounded,
      confirmLabel: spec.confirmLabel,
      cancelLabel: spec.cancelLabel,
      onConfirm: () => onActionSelected(
        WorkflowActionSelection.silent(spec.confirmPayload),
      ),
      onCancel: () => onActionSelected(
        WorkflowActionSelection.silent(spec.cancelPayload),
      ),
      isDark: isDark,
    );
  }

  Widget _buildModificationConfirmationCard(
    BuildContext context,
    ModificationConfirmationSpec spec,
  ) {
    final accentColor = Theme.of(context).primaryColor;

    return AiConfirmationCardShell(
      accentColor: accentColor,
      icon: Icons.edit_note_rounded,
      title: spec.title,
      trailingHeader: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '共 ${spec.proposals.length} 筆',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: accentColor,
          ),
        ),
      ),
      scopeSummary: spec.scopeSummary,
      previewChild: spec.proposals.isEmpty
          ? null
          : AiExpandableList<TransactionModificationProposal>(
              items: spec.proposals,
              isDark: isDark,
              accentColor: accentColor,
              itemBuilder: (context, proposal) =>
                  TransactionModificationDiffRow(
                proposal: proposal,
                isDark: isDark,
                accentColor: accentColor,
              ),
            ),
      confirmIcon: Icons.check_rounded,
      confirmLabel: spec.confirmLabel,
      cancelLabel: spec.cancelLabel,
      onConfirm: () => onActionSelected(
        WorkflowActionSelection.silent(spec.confirmPayload),
      ),
      onCancel: () => onActionSelected(
        WorkflowActionSelection.silent(spec.cancelPayload),
      ),
      isDark: isDark,
    );
  }
}
