import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_preferences.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';

class SettingsNotifier extends AsyncNotifier<SettingsState> {
  @override
  Future<SettingsState> build() async {
    final repo = ref.read(settingsRepositoryProvider);

    final themeMode = await repo.getThemeMode();
    final isPrivacyModeEnabled = await repo.getPrivacyMode();
    final currencyPreferences = await repo.getCurrencyPreferences();
    final isNotificationLogEnabled = await repo.getNotificationLogEnabled();
    final isApiLogEnabled = await repo.getApiLogEnabled();

    return SettingsState(
      themeMode: themeMode,
      isPrivacyModeEnabled: isPrivacyModeEnabled,
      currencyPreferences: currencyPreferences,
      isNotificationLogEnabled: isNotificationLogEnabled,
      isApiLogEnabled: isApiLogEnabled,
    );
  }

  void _mutateState(SettingsState Function(SettingsState) update) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(update(current));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(settingsRepositoryProvider).setThemeMode(mode);
    _mutateState((s) => s.copyWith(themeMode: mode));
  }

  Future<void> setPrivacyMode(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setPrivacyMode(enabled);
    _mutateState((s) => s.copyWith(isPrivacyModeEnabled: enabled));
  }

  Future<void> selectPrimaryCurrency(String code) async {
    final current = state.value;
    if (current == null) return;

    final nextPrefs = current.currencyPreferences.selectPrimary(code);
    await ref.read(settingsRepositoryProvider).saveCurrencyPreferences(nextPrefs);
    _mutateState((s) => s.copyWith(currencyPreferences: nextPrefs));
  }

  Future<void> toggleCurrencyEnabled(String code, bool enabled) async {
    final current = state.value;
    if (current == null) return;

    final nextPrefs = current.currencyPreferences.setEnabled(code, enabled);
    await ref.read(settingsRepositoryProvider).saveCurrencyPreferences(nextPrefs);
    _mutateState((s) => s.copyWith(currencyPreferences: nextPrefs));
  }

  Future<void> setNotificationLogEnabled(bool enabled) async {
    await ref
        .read(settingsRepositoryProvider)
        .setNotificationLogEnabled(enabled);
    _mutateState((s) => s.copyWith(isNotificationLogEnabled: enabled));
  }

  Future<void> setApiLogEnabled(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setApiLogEnabled(enabled);
    _mutateState((s) => s.copyWith(isApiLogEnabled: enabled));
  }
}

class SettingsState {
  final ThemeMode themeMode;
  final bool isPrivacyModeEnabled;
  final CurrencyPreferences currencyPreferences;
  final bool isNotificationLogEnabled;
  final bool isApiLogEnabled;

  const SettingsState({
    required this.themeMode,
    required this.isPrivacyModeEnabled,
    required this.currencyPreferences,
    this.isNotificationLogEnabled = true,
    this.isApiLogEnabled = true,
  });

  String get primaryCurrencyCode => currencyPreferences.primaryCode;
  List<String> get enabledCurrencyCodes => currencyPreferences.enabledCodes;
  Currency get primaryCurrency => currencyPreferences.primaryCurrency;

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? isPrivacyModeEnabled,
    CurrencyPreferences? currencyPreferences,
    bool? isNotificationLogEnabled,
    bool? isApiLogEnabled,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      isPrivacyModeEnabled: isPrivacyModeEnabled ?? this.isPrivacyModeEnabled,
      currencyPreferences: currencyPreferences ?? this.currencyPreferences,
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
