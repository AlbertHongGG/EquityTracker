import 'package:flutter/material.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_text_field.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';

/// 全域關鍵字（Body / Exclude）共用編輯 Sheet
class GlobalKeywordsSheet extends StatefulWidget {
  final String title;
  final String fieldLabel;
  final String hint;
  final String helperText;
  final List<String> initialKeywords;
  final List<String> defaultKeywords;
  final ValueChanged<List<String>> onSave;

  const GlobalKeywordsSheet({
    super.key,
    required this.title,
    required this.fieldLabel,
    required this.hint,
    required this.helperText,
    required this.initialKeywords,
    required this.defaultKeywords,
    required this.onSave,
  });

  static Future<void> show({
    required BuildContext context,
    required String title,
    required String fieldLabel,
    required String hint,
    required String helperText,
    required List<String> initialKeywords,
    required List<String> defaultKeywords,
    required ValueChanged<List<String>> onSave,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => GlobalKeywordsSheet(
        title: title,
        fieldLabel: fieldLabel,
        hint: hint,
        helperText: helperText,
        initialKeywords: initialKeywords,
        defaultKeywords: defaultKeywords,
        onSave: onSave,
      ),
    );
  }

  @override
  State<GlobalKeywordsSheet> createState() => _GlobalKeywordsSheetState();
}

class _GlobalKeywordsSheetState extends State<GlobalKeywordsSheet> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialKeywords.join(', '));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _handleSave() {
    final parsed = GlobalKeywordPolicy.parseCommaSeparated(_ctrl.text);
    widget.onSave(parsed);
    Navigator.of(context).pop();
  }

  void _handleReset() {
    _ctrl.text = widget.defaultKeywords.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText = isDark
        ? Colors.white.withValues(alpha: 0.60)
        : Colors.black.withValues(alpha: 0.55);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.80,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LensWiseSheetHandle(isDark: isDark),
              LensWiseSheetHeader(
                title: widget.title,
                onConfirm: _handleSave,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24)
                      .copyWith(bottom: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LensWiseTextField(
                        controller: _ctrl,
                        label: widget.fieldLabel,
                        hint: widget.hint,
                        maxLines: 5,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.helperText,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: secondaryText,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _handleReset,
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: const Text('Reset to Defaults'),
                          style: TextButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
