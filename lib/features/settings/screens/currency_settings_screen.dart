import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';

class CurrencySettingsScreen extends ConsumerWidget {
  const CurrencySettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsNotifierProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Currencies',
          style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (settings) {
          final primaryCode = settings.primaryCurrencyCode;
          final enabledCodes = settings.enabledCurrencyCodes;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Text(
                  '選擇「主幣別」作為預設顯示幣別，並勾選常用幣別以顯示於首頁與統計頁的快速切換列。',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ...CurrencyRegistry.supported.map((currency) {
                final isPrimary = currency.code == primaryCode;
                final isEnabled = enabledCodes.contains(currency.code);

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: isPrimary
                        ? Border.all(color: primaryColor, width: 1.5)
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    leading: Container(
                      width: 44,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isPrimary
                            ? primaryColor.withValues(alpha: 0.14)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.07)
                                : Colors.black.withValues(alpha: 0.04)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        currency.symbol,
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isPrimary
                              ? primaryColor
                              : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ),
                    title: Row(
                      children: [
                        Text(
                          currency.code,
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (isPrimary) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '主幣別',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      '${currency.displayName} · ${currency.minorUnitDigits} 位小數',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isPrimary)
                          TextButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(settingsNotifierProvider.notifier)
                                  .setPrimaryCurrencyCode(currency.code);
                              ref
                                  .read(inAppNotificationServiceProvider)
                                  .showSuccess('主幣別已設為 ${currency.code}');
                            },
                            child: const Text('設為主幣別'),
                          ),
                        Checkbox(
                          value: isEnabled,
                          activeColor: primaryColor,
                          onChanged: isPrimary
                              ? null
                              : (checked) {
                                  HapticFeedback.selectionClick();
                                  final next = List<String>.from(enabledCodes);
                                  if (checked == true) {
                                    if (!next.contains(currency.code)) {
                                      next.add(currency.code);
                                    }
                                  } else {
                                    next.remove(currency.code);
                                  }
                                  ref
                                      .read(settingsNotifierProvider.notifier)
                                      .setEnabledCurrencyCodes(next);
                                },
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
