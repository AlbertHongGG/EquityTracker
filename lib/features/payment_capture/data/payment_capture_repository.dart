import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_config.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';

class PaymentCaptureRepository {
  static const String _keyEnabled = 'payment_capture_enabled';
  static const String _keyNotifyOnSuccess = 'payment_capture_notify_on_success';
  static const String _keyDefaultCategoryId = 'payment_capture_default_category_id';
  static const String _keyRulesV1 = 'payment_capture_rules_v1';

  final SharedPreferences _prefs;

  PaymentCaptureRepository(this._prefs);

  Future<CaptureConfig> loadConfig() async {
    final isEnabled = _prefs.getBool(_keyEnabled) ?? true;
    final notifyOnSuccess = _prefs.getBool(_keyNotifyOnSuccess) ?? true;
    final defaultCategoryId = _prefs.getString(_keyDefaultCategoryId);
    final rules = await getRules();
    return CaptureConfig(
      isEnabled: isEnabled,
      notifyOnSuccess: notifyOnSuccess,
      defaultCategoryId: defaultCategoryId,
      rules: rules,
    );
  }

  Future<void> setEnabled(bool value) async {
    await _prefs.setBool(_keyEnabled, value);
  }

  Future<void> setNotifyOnSuccess(bool value) async {
    await _prefs.setBool(_keyNotifyOnSuccess, value);
  }

  Future<void> setDefaultCategoryId(String? categoryId) async {
    if (categoryId == null || categoryId.isEmpty) {
      await _prefs.remove(_keyDefaultCategoryId);
    } else {
      await _prefs.setString(_keyDefaultCategoryId, categoryId);
    }
  }

  Future<List<CaptureRule>> getRules() async {
    final jsonStr = _prefs.getString(_keyRulesV1);
    if (jsonStr == null || jsonStr.isEmpty) {
      final defaults = List<CaptureRule>.from(defaultCaptureRules);
      await saveRules(defaults);
      return defaults;
    }

    try {
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      return decoded
          .map((item) => CaptureRule.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      final defaults = List<CaptureRule>.from(defaultCaptureRules);
      await saveRules(defaults);
      return defaults;
    }
  }

  Future<void> saveRules(List<CaptureRule> rules) async {
    final payload = rules.map((r) => r.toJson()).toList();
    await _prefs.setString(_keyRulesV1, jsonEncode(payload));
  }

  Future<void> resetToDefaultRules() async {
    await _prefs.remove(_keyRulesV1);
    await saveRules(List<CaptureRule>.from(defaultCaptureRules));
  }

  Future<Map<String, dynamic>> exportState() async {
    final rules = await getRules();
    return {
      'enabled': _prefs.getBool(_keyEnabled) ?? true,
      'notify_on_success': _prefs.getBool(_keyNotifyOnSuccess) ?? true,
      'default_category_id': _prefs.getString(_keyDefaultCategoryId),
      'rules': rules.map((r) => r.toJson()).toList(),
    };
  }

  Future<void> importState(Map<String, dynamic> state) async {
    if (state['enabled'] is bool) {
      await setEnabled(state['enabled'] as bool);
    }
    if (state['notify_on_success'] is bool) {
      await setNotifyOnSuccess(state['notify_on_success'] as bool);
    }
    if (state.containsKey('default_category_id')) {
      await setDefaultCategoryId(state['default_category_id'] as String?);
    }
    if (state['rules'] is List) {
      final parsed = (state['rules'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CaptureRule.fromJson)
          .toList();
      if (parsed.isNotEmpty) {
        await saveRules(parsed);
      }
    }
  }
}
