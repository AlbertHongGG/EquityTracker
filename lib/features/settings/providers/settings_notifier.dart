import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';

class SettingsNotifier extends AsyncNotifier<SettingsState> {
  @override
  Future<SettingsState> build() async {
    final repo = ref.read(settingsRepositoryProvider);

    final themeMode = await repo.getThemeMode();
    final isPrivacyModeEnabled = await repo.getPrivacyMode();
    final primaryCurrencyCode = await repo.getPrimaryCurrencyCode();
    final enabledCurrencyCodes = await repo.getEnabledCurrencyCodes();
    final isNotificationLogEnabled = await repo.getNotificationLogEnabled();
    final isApiLogEnabled = await repo.getApiLogEnabled();

    return SettingsState(
      themeMode: themeMode,
      isPrivacyModeEnabled: isPrivacyModeEnabled,
      primaryCurrencyCode: primaryCurrencyCode,
      enabledCurrencyCodes: enabledCurrencyCodes,
      isNotificationLogEnabled: isNotificationLogEnabled,
      isApiLogEnabled: isApiLogEnabled,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(settingsRepositoryProvider).setThemeMode(mode);
    if (state.hasValue) {
      state = AsyncValue.data(state.value!.copyWith(themeMode: mode));
    }
  }

  Future<void> setPrivacyMode(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setPrivacyMode(enabled);
    if (state.hasValue) {
      state = AsyncValue.data(
        state.value!.copyWith(isPrivacyModeEnabled: enabled),
      );
    }
  }

  Future<void> setPrimaryCurrencyCode(String code) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.setPrimaryCurrencyCode(code);
    final updatedPrimary = await repo.getPrimaryCurrencyCode();
    final updatedEnabled = await repo.getEnabledCurrencyCodes();
    if (state.hasValue) {
      state = AsyncValue.data(
        state.value!.copyWith(
          primaryCurrencyCode: updatedPrimary,
          enabledCurrencyCodes: updatedEnabled,
        ),
      );
    }
  }

  Future<void> setEnabledCurrencyCodes(List<String> codes) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.setEnabledCurrencyCodes(codes);
    final updatedEnabled = await repo.getEnabledCurrencyCodes();
    if (state.hasValue) {
      state = AsyncValue.data(
        state.value!.copyWith(enabledCurrencyCodes: updatedEnabled),
      );
    }
  }

  Future<void> setNotificationLogEnabled(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setNotificationLogEnabled(enabled);
    if (state.hasValue) {
      state = AsyncValue.data(
        state.value!.copyWith(isNotificationLogEnabled: enabled),
      );
    }
  }

  Future<void> setApiLogEnabled(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setApiLogEnabled(enabled);
    if (state.hasValue) {
      state = AsyncValue.data(
        state.value!.copyWith(isApiLogEnabled: enabled),
      );
    }
  }
}

class SettingsState {
  final ThemeMode themeMode;
  final bool isPrivacyModeEnabled;
  final String primaryCurrencyCode;
  final List<String> enabledCurrencyCodes;
  final bool isNotificationLogEnabled;
  final bool isApiLogEnabled;

  const SettingsState({
    required this.themeMode,
    required this.isPrivacyModeEnabled,
    required this.primaryCurrencyCode,
    required this.enabledCurrencyCodes,
    this.isNotificationLogEnabled = true,
    this.isApiLogEnabled = true,
  });

  Currency get primaryCurrency => CurrencyRegistry.of(primaryCurrencyCode);

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? isPrivacyModeEnabled,
    String? primaryCurrencyCode,
    List<String>? enabledCurrencyCodes,
    bool? isNotificationLogEnabled,
    bool? isApiLogEnabled,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      isPrivacyModeEnabled: isPrivacyModeEnabled ?? this.isPrivacyModeEnabled,
      primaryCurrencyCode: primaryCurrencyCode ?? this.primaryCurrencyCode,
      enabledCurrencyCodes: enabledCurrencyCodes ?? this.enabledCurrencyCodes,
      isNotificationLogEnabled:
          isNotificationLogEnabled ?? this.isNotificationLogEnabled,
      isApiLogEnabled: isApiLogEnabled ?? this.isApiLogEnabled,
    );
  }
}

final settingsNotifierProvider =
    AsyncNotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);
