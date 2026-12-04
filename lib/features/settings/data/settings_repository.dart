import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';

class SettingsRepository {
  static const String _themeKey = 'theme_mode';
  static const String _privacyKey = 'privacy_mode';
  static const String _primaryCurrencyKey = 'primary_currency_code';
  static const String _enabledCurrenciesKey = 'enabled_currency_codes';
  static const String _notificationLogKey = 'pref_notification_logging_enabled';
  static const String _apiLogKey = 'pref_api_logging_enabled';

  Future<ThemeMode> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_themeKey);
    if (themeIndex == null) return ThemeMode.system;
    return ThemeMode.values[themeIndex];
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeKey, mode.index);
  }

  Future<bool> getPrivacyMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_privacyKey) ?? false;
  }

  Future<void> setPrivacyMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_privacyKey, enabled);
  }

  Future<String> getPrimaryCurrencyCode() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_primaryCurrencyKey);
    final currency = CurrencyRegistry.tryOf(raw);
    return currency?.code ?? CurrencyRegistry.defaultPrimaryCode;
  }

  Future<void> setPrimaryCurrencyCode(String code) async {
    final normalized = CurrencyRegistry.of(code).code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_primaryCurrencyKey, normalized);
    // 確保主幣別永遠包含在常用幣別清單內且置頂
    final enabled = await getEnabledCurrencyCodes();
    if (!enabled.contains(normalized)) {
      await setEnabledCurrencyCodes([normalized, ...enabled]);
    }
  }

  Future<List<String>> getEnabledCurrencyCodes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_enabledCurrenciesKey);
    if (raw == null || raw.isEmpty) {
      return List<String>.from(CurrencyRegistry.defaultEnabledCodes);
    }
    final valid = <String>[];
    for (final code in raw) {
      final resolved = CurrencyRegistry.tryOf(code);
      if (resolved != null && !valid.contains(resolved.code)) {
        valid.add(resolved.code);
      }
    }
    return valid.isEmpty
        ? List<String>.from(CurrencyRegistry.defaultEnabledCodes)
        : valid;
  }

  Future<void> setEnabledCurrencyCodes(List<String> codes) async {
    final primary = await getPrimaryCurrencyCode();
    final normalized = <String>[primary];
    for (final code in codes) {
      final resolved = CurrencyRegistry.of(code).code;
      if (!normalized.contains(resolved)) {
        normalized.add(resolved);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_enabledCurrenciesKey, normalized);
  }

  Future<bool> getNotificationLogEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationLogKey) ?? true;
  }

  Future<void> setNotificationLogEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationLogKey, enabled);
  }

  Future<bool> getApiLogEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_apiLogKey) ?? true;
  }

  Future<void> setApiLogEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_apiLogKey, enabled);
  }
}
