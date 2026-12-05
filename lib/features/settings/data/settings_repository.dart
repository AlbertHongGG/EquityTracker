import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/currency/currency_preferences.dart';

class SettingsRepository {
  static const String _themeKey = 'theme_mode';
  static const String _privacyKey = 'privacy_mode';
  static const String _primaryCurrencyKey = 'primary_currency_code';
  static const String _enabledCurrenciesKey = 'enabled_currency_codes';
  static const String _notificationLogKey = 'pref_notification_logging_enabled';
  static const String _apiLogKey = 'pref_api_logging_enabled';

  final SharedPreferences _prefs;

  SettingsRepository(this._prefs);

  Future<ThemeMode> getThemeMode() async {
    final themeIndex = _prefs.getInt(_themeKey);
    if (themeIndex == null ||
        themeIndex < 0 ||
        themeIndex >= ThemeMode.values.length) {
      return ThemeMode.system;
    }
    return ThemeMode.values[themeIndex];
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setInt(_themeKey, mode.index);
  }

  Future<bool> getPrivacyMode() async {
    return _prefs.getBool(_privacyKey) ?? false;
  }

  Future<void> setPrivacyMode(bool enabled) async {
    await _prefs.setBool(_privacyKey, enabled);
  }

  Future<CurrencyPreferences> getCurrencyPreferences() async {
    return CurrencyPreferences.create(
      primaryCode: _prefs.getString(_primaryCurrencyKey),
      enabledCodes: _prefs.getStringList(_enabledCurrenciesKey),
    );
  }

  Future<void> saveCurrencyPreferences(CurrencyPreferences prefs) async {
    await _prefs.setString(_primaryCurrencyKey, prefs.primaryCode);
    await _prefs.setStringList(_enabledCurrenciesKey, prefs.enabledCodes);
  }

  Future<bool> getNotificationLogEnabled() async {
    return _prefs.getBool(_notificationLogKey) ?? true;
  }

  Future<void> setNotificationLogEnabled(bool enabled) async {
    await _prefs.setBool(_notificationLogKey, enabled);
  }

  Future<bool> getApiLogEnabled() async {
    return _prefs.getBool(_apiLogKey) ?? true;
  }

  Future<void> setApiLogEnabled(bool enabled) async {
    await _prefs.setBool(_apiLogKey, enabled);
  }
}
