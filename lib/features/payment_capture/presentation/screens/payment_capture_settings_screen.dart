import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/core/widgets/immersive_scaffold.dart';
import 'package:equity_tracker/core/widgets/premium_config_header.dart';
import 'package:equity_tracker/core/widgets/sheet/permission_request_sheet.dart';
import 'package:equity_tracker/core/widgets/sheet/swipe_to_confirm_drawer.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/providers/category_notifier.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/presentation/providers/payment_capture_providers.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/capture_rule_sheet.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/capture_rule_tile.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/category_picker_sheet.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/global_keywords_sheet.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_section.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_tile.dart';

class PaymentCaptureSettingsScreen extends ConsumerStatefulWidget {
  const PaymentCaptureSettingsScreen({super.key});

  @override
  ConsumerState<PaymentCaptureSettingsScreen> createState() =>
      _PaymentCaptureSettingsScreenState();
}

class _PaymentCaptureSettingsScreenState
    extends ConsumerState<PaymentCaptureSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(paymentCaptureNotifierProvider.notifier).checkPermission();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(paymentCaptureNotifierProvider.notifier).checkPermission();
    }
  }

  String _resolveDefaultCategoryName(
    List<CategoryModel> categories,
    String? defaultCategoryId,
  ) {
    if (defaultCategoryId == null || categories.isEmpty) return 'Not Set';
    final matched = categories.where((c) => c.id == defaultCategoryId);
    return matched.isNotEmpty ? matched.first.name : 'Not Set';
  }

  void _handleMasterToggle(PaymentCaptureState state, bool enabled) {
    final notifier = ref.read(paymentCaptureNotifierProvider.notifier);
    if (enabled && !state.isPermissionGranted) {
      PermissionRequestSheet.show(
        context: context,
        headerTitle: 'PAYMENT CAPTURE',
        icon: Icons.notifications_active_rounded,
        title: 'Enable Notification Access',
        subtitle: 'Allow reading payment alerts to auto-log expenses',
        buttonText: 'Grant Access',
        onConfirm: notifier.requestPermissionForEnabling,
      );
      return;
    }
    notifier.toggleEnabled(enabled);
  }

  void _openRuleEditor(
    List<CategoryModel> categories, [
    CaptureRule? initialRule,
  ]) {
    CaptureRuleSheet.show(
      context: context,
      initialRule: initialRule,
      categories: categories,
      onSave: (rule) {
        ref.read(paymentCaptureNotifierProvider.notifier).saveRule(rule);
        ref.read(inAppNotificationServiceProvider).showSuccess(
              initialRule != null
                  ? 'Updated ${rule.name}'
                  : 'Added ${rule.name}',
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(paymentCaptureNotifierProvider);
    final categoriesAsync = ref.watch(categoryListProvider);
    final theme = Theme.of(context);

    return ImmersiveScaffold(
      body: stateAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to load: $e')),
        data: (state) {
          final expenseCategories = (categoriesAsync.value ?? [])
              .where((c) => c.type == TransactionType.expense && c.isEnabled)
              .toList();

          final defaultCatName = _resolveDefaultCategoryName(
            expenseCategories,
            state.defaultCategoryId,
          );

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const PremiumConfigHeader(
                title: 'Payment\nCapture',
                subtitle: 'NOTIFICATION LISTENER',
              ),
              SettingsSection(
                title: 'GENERAL',
                children: [
                  SettingsTile(
                    icon: Icons.bolt_rounded,
                    iconColor: Colors.amber.shade700,
                    title: 'Auto-Capture',
                    subtitle: 'Log transactions from alerts',
                    trailing: AppSwitch(
                      value: state.isActive,
                      onChanged: (val) => _handleMasterToggle(state, val),
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.notifications_none_rounded,
                    title: 'Capture Alerts',
                    subtitle: 'Notify when logged',
                    trailing: AppSwitch(
                      value: state.notifyOnSuccess,
                      onChanged: (val) {
                        ref
                            .read(paymentCaptureNotifierProvider.notifier)
                            .toggleNotifyOnSuccess(val);
                      },
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.credit_card_rounded,
                    iconColor: Colors.orange,
                    title: 'Default Category',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          defaultCatName,
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.grey,
                          size: 20,
                        ),
                      ],
                    ),
                    onTap: () {
                      CategoryPickerSheet.show(
                        context: context,
                        categories: expenseCategories,
                        selectedCategoryId: state.defaultCategoryId,
                        title: 'DEFAULT CATEGORY',
                        onCategorySelected: (catId) {
                          ref
                              .read(paymentCaptureNotifierProvider.notifier)
                              .setDefaultCategoryId(catId);
                        },
                      );
                    },
                  ),
                ],
              ),
              SettingsSection(
                title: 'GLOBAL KEYWORDS',
                children: [
                  SettingsTile(
                    icon: Icons.filter_alt_outlined,
                    iconColor: Colors.teal,
                    title: 'Body Keywords',
                    subtitle: 'Shared match words',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${state.globalKeywords.bodyKeywords.length} items',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.grey,
                          size: 20,
                        ),
                      ],
                    ),
                    onTap: () {
                      GlobalKeywordsSheet.show(
                        context: context,
                        title: 'GLOBAL BODY KEYWORDS',
                        fieldLabel: 'Body Keywords',
                        hint: 'e.g. 消費, 刷卡, 付款, 元',
                        helperText:
                            'Shared across all rules. Local rule Exclude Keywords override these.',
                        initialKeywords: state.globalKeywords.bodyKeywords,
                        defaultKeywords: defaultGlobalBodyKeywords,
                        onSave: (keywords) {
                          ref
                              .read(paymentCaptureNotifierProvider.notifier)
                              .updateGlobalBodyKeywords(keywords);
                          ref
                              .read(inAppNotificationServiceProvider)
                              .showSuccess('Updated global body keywords');
                        },
                      );
                    },
                  ),
                  SettingsTile(
                    icon: Icons.block_rounded,
                    iconColor: Colors.redAccent,
                    title: 'Exclude Keywords',
                    subtitle: 'Shared ignore words',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${state.globalKeywords.excludeKeywords.length} items',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.grey,
                          size: 20,
                        ),
                      ],
                    ),
                    onTap: () {
                      GlobalKeywordsSheet.show(
                        context: context,
                        title: 'GLOBAL EXCLUDE KEYWORDS',
                        fieldLabel: 'Exclude Keywords',
                        hint: 'e.g. 驗證碼, OTP, 帳單, 退款',
                        helperText:
                            'Shared across all rules. Local rule Body Keywords override these.',
                        initialKeywords: state.globalKeywords.excludeKeywords,
                        defaultKeywords: defaultGlobalExcludeKeywords,
                        onSave: (keywords) {
                          ref
                              .read(paymentCaptureNotifierProvider.notifier)
                              .updateGlobalExcludeKeywords(keywords);
                          ref
                              .read(inAppNotificationServiceProvider)
                              .showSuccess('Updated global exclude keywords');
                        },
                      );
                    },
                  ),
                ],
              ),
              SettingsSection(
                title: 'CAPTURE RULES',
                trailing: GestureDetector(
                  onTap: () => _openRuleEditor(expenseCategories),
                  child: Text(
                    '+ Add Rule',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                children: state.rules.map((rule) {
                  return CaptureRuleTile(
                    rule: rule,
                    onTap: () => _openRuleEditor(expenseCategories, rule),
                    onLongPress: () {
                      SwipeToConfirmDrawer.show(
                        context: context,
                        title: 'DELETE ${rule.name} RULE',
                        onConfirm: () {
                          ref
                              .read(paymentCaptureNotifierProvider.notifier)
                              .deleteRule(rule.id);
                        },
                      );
                    },
                    onToggle: (val) {
                      ref
                          .read(paymentCaptureNotifierProvider.notifier)
                          .toggleRule(rule.id, val);
                    },
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}
