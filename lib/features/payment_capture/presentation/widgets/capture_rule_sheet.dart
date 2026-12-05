import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_text_field.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/match_policy.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/category_picker_sheet.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

class CaptureRuleSheet extends ConsumerStatefulWidget {
  final CaptureRule? initialRule;
  final List<CategoryModel> categories;
  final ValueChanged<CaptureRule> onSave;

  const CaptureRuleSheet({
    super.key,
    this.initialRule,
    required this.categories,
    required this.onSave,
  });

  static Future<void> show({
    required BuildContext context,
    CaptureRule? initialRule,
    required List<CategoryModel> categories,
    required ValueChanged<CaptureRule> onSave,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => CaptureRuleSheet(
        initialRule: initialRule,
        categories: categories,
        onSave: onSave,
      ),
    );
  }

  @override
  ConsumerState<CaptureRuleSheet> createState() => _CaptureRuleSheetState();
}

class _CaptureRuleSheetState extends ConsumerState<CaptureRuleSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _txTitleCtrl;
  late final TextEditingController _titleKwCtrl;
  late final TextEditingController _bodyKwCtrl;
  late final TextEditingController _excludeKwCtrl;
  late final TextEditingController _pkgCtrl;

  late MatchPolicy _matchPolicy;
  String? _selectedCategoryId;
  String? _selectedCurrencyCode;

  @override
  void initState() {
    super.initState();
    final rule = widget.initialRule;
    _nameCtrl = TextEditingController(text: rule?.name ?? '');
    _txTitleCtrl = TextEditingController(text: rule?.transactionTitle ?? '');
    _titleKwCtrl =
        TextEditingController(text: rule?.titleKeywords.join(', ') ?? '');
    _bodyKwCtrl = TextEditingController(
      text: (rule?.bodyKeywords ?? commonExpenseKeywords).join(', '),
    );
    _excludeKwCtrl = TextEditingController(
      text: (rule?.excludeKeywords ?? commonExcludeKeywords).join(', '),
    );
    _pkgCtrl = TextEditingController(text: rule?.packageNames.join(', ') ?? '');
    _matchPolicy = rule?.matchPolicy ?? MatchPolicy.packageOrTitle;
    _selectedCategoryId = rule?.categoryId;
    _selectedCurrencyCode = rule?.currencyCode;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _txTitleCtrl.dispose();
    _titleKwCtrl.dispose();
    _bodyKwCtrl.dispose();
    _excludeKwCtrl.dispose();
    _pkgCtrl.dispose();
    super.dispose();
  }

  List<String> _splitKeywords(String text) {
    return text
        .split(RegExp(r'[,，]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final txTitle = _txTitleCtrl.text.trim();
    final titleKw = _splitKeywords(_titleKwCtrl.text);

    if (name.isEmpty || txTitle.isEmpty || titleKw.isEmpty) {
      ref.read(inAppNotificationServiceProvider).showWarning(
            'Enter provider name, transaction title, and title keywords',
          );
      return;
    }

    final bodyKw = _splitKeywords(_bodyKwCtrl.text);
    final excludeKw = _splitKeywords(_excludeKwCtrl.text);
    final pkgNames = _splitKeywords(_pkgCtrl.text);

    final rule = CaptureRule(
      id: widget.initialRule?.id ??
          'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      matchPolicy: _matchPolicy,
      packageNames: pkgNames,
      titleKeywords: titleKw,
      bodyKeywords: bodyKw.isNotEmpty ? bodyKw : commonExpenseKeywords,
      excludeKeywords: excludeKw.isNotEmpty ? excludeKw : commonExcludeKeywords,
      transactionTitle: txTitle,
      categoryId: _selectedCategoryId,
      currencyCode: _selectedCurrencyCode,
      isEnabled: widget.initialRule?.isEnabled ?? true,
      isPreset: widget.initialRule?.isPreset ?? false,
    );

    widget.onSave(rule);
    Navigator.pop(context);
  }

  String _resolveCategoryLabel() {
    if (_selectedCategoryId == null) return 'Use Global Default';
    final matched = widget.categories.where((c) => c.id == _selectedCategoryId);
    return matched.isNotEmpty ? matched.first.name : 'Use Global Default';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = widget.initialRule != null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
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
                title: isEditing ? 'EDIT RULE' : 'ADD RULE',
                onConfirm: _submit,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24)
                      .copyWith(bottom: 32),
                  child: Column(
                    children: [
                      LensWiseTextField(
                        controller: _nameCtrl,
                        label: 'Provider Name',
                        hint: 'e.g. 玉山銀行, LINE Pay',
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _txTitleCtrl,
                        label: 'Transaction Title',
                        hint: 'e.g. 玉山銀行刷卡',
                      ),
                      const SizedBox(height: 14),
                      _buildSelectorField(
                        context: context,
                        label: 'Category',
                        value: _resolveCategoryLabel(),
                        onTap: () {
                          CategoryPickerSheet.show(
                            context: context,
                            categories: widget.categories,
                            selectedCategoryId: _selectedCategoryId,
                            showDefaultOption: true,
                            title: 'SELECT CATEGORY',
                            onCategorySelected: (catId) {
                              setState(() => _selectedCategoryId = catId);
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      _buildSelectorField(
                        context: context,
                        label: 'Currency (Optional)',
                        value: _selectedCurrencyCode == null
                            ? 'Follow Primary Currency'
                            : '${_selectedCurrencyCode!} (${CurrencyRegistry.of(_selectedCurrencyCode!).symbol})',
                        onTap: () async {
                          final currencies = await loadRankedCurrencies(
                            ref,
                            CurrencyUsageScope.bookkeeping,
                            ensureCode: _selectedCurrencyCode,
                          );
                          if (!context.mounted) return;
                          final picked = await CurrencyPickerSheet.show(
                            context,
                            currencies: currencies,
                            selectedCode: _selectedCurrencyCode ??
                                CurrencyRegistry.defaultPrimaryCode,
                            title: 'RULE CURRENCY',
                          );
                          if (picked != null && mounted) {
                            setState(() => _selectedCurrencyCode = picked.code);
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      _buildSelectorField(
                        context: context,
                        label: 'Match Mode',
                        value: _matchPolicy == MatchPolicy.packageAndTitle
                            ? 'Package + Title (Strict)'
                            : 'Package or Title (Standard)',
                        onTap: () {
                          setState(() {
                            _matchPolicy =
                                _matchPolicy == MatchPolicy.packageOrTitle
                                    ? MatchPolicy.packageAndTitle
                                    : MatchPolicy.packageOrTitle;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _titleKwCtrl,
                        label: 'Title Keywords',
                        hint: 'e.g. 玉山, LINE 錢包',
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _bodyKwCtrl,
                        label: 'Body Keywords',
                        hint: 'e.g. 消費, 刷卡',
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _excludeKwCtrl,
                        label: 'Exclude Keywords',
                        hint: 'e.g. 驗證碼, 帳單',
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _pkgCtrl,
                        label: 'Package Names',
                        hint: 'e.g. com.esunbank',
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

  Widget _buildSelectorField({
    required BuildContext context,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final secondaryTextColor = isDark
        ? Colors.white.withValues(alpha: 0.54)
        : Colors.black.withValues(alpha: 0.54);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.15)
        : Colors.black.withValues(alpha: 0.12);
    final labelColor =
        isDark ? Colors.white.withValues(alpha: 0.70) : const Color(0xFF475569);

    final labelStyle = TextStyle(
      fontFamily: 'Outfit',
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: labelColor,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: labelStyle,
          floatingLabelStyle: labelStyle,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor),
          ),
          suffixIcon: Icon(
            Icons.arrow_drop_down_rounded,
            size: 26,
            color: secondaryTextColor,
          ),
        ),
        child: Text(
          value,
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
