import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_preferences.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/immersive_scaffold.dart';
import 'package:equity_tracker/core/widgets/premium_config_header.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_section.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_tile.dart';
import 'package:equity_tracker/features/settings/widgets/currency/currency_toggle_tile.dart';

class CurrencySettingsScreen extends ConsumerWidget {
  const CurrencySettingsScreen({super.key});

  List<Currency> _orderedCurrencies(CurrencyPreferences prefs) {
    final primary = prefs.primaryCurrency;
    return [
      primary,
      ...CurrencyRegistry.supported.where((c) => c.code != primary.code),
    ];
  }

  Future<void> _pickPrimaryCurrency(
    BuildContext context,
    WidgetRef ref,
    CurrencyPreferences prefs,
  ) async {
    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: _orderedCurrencies(prefs),
      selectedCode: prefs.primaryCode,
      title: 'PRIMARY CURRENCY',
    );
    if (picked == null || picked.code == prefs.primaryCode) return;

    await ref
        .read(settingsNotifierProvider.notifier)
        .selectPrimaryCurrency(picked.code);
    ref
        .read(inAppNotificationServiceProvider)
        .showSuccess('Primary currency set to ${picked.code}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsNotifierProvider);
    final theme = Theme.of(context);

    return ImmersiveScaffold(
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to load: $e')),
        data: (settings) {
          final prefs = settings.currencyPreferences;
          final currencies = _orderedCurrencies(prefs);

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const PremiumConfigHeader(
                title: 'Currencies',
                subtitle: 'MULTI-CURRENCY',
              ),
              SettingsSection(
                title: 'DEFAULT',
                children: [
                  SettingsTile(
                    icon: Icons.account_balance_wallet_rounded,
                    iconColor: theme.colorScheme.primary,
                    title: 'Primary Currency',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          prefs.primaryCode,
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
                    onTap: () => _pickPrimaryCurrency(context, ref, prefs),
                  ),
                ],
              ),
              SettingsSection(
                title: 'ACTIVE CURRENCIES',
                children: currencies.map((currency) {
                  return CurrencyToggleTile(
                    currency: currency,
                    isPrimary: prefs.isPrimary(currency.code),
                    isEnabled: prefs.isEnabled(currency.code),
                    onToggle: (enabled) {
                      HapticFeedback.selectionClick();
                      ref
                          .read(settingsNotifierProvider.notifier)
                          .toggleCurrencyEnabled(currency.code, enabled);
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
