import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_config.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';

class PaymentCaptureRepository {
  static const String _keyEnabled = 'payment_capture_enabled';
  static const String _keyNotifyOnSuccess = 'payment_capture_notify_on_success';
  static const String _keyDefaultCategoryId =
      'payment_capture_default_category_id';
  static const String _keyGlobalBodyKeywords =
      'payment_capture_global_body_keywords';
  static const String _keyGlobalExcludeKeywords =
      'payment_capture_global_exclude_keywords';
  static const String _keyRulesV2 = 'payment_capture_rules_v2';

  final SharedPreferences _prefs;

  PaymentCaptureRepository(this._prefs);

  Future<CaptureConfig> loadConfig() async {
    final isEnabled = _prefs.getBool(_keyEnabled) ?? true;
    final notifyOnSuccess = _prefs.getBool(_keyNotifyOnSuccess) ?? true;
    final defaultCategoryId = _prefs.getString(_keyDefaultCategoryId);
    final globalKeywords = await getGlobalKeywords();
    final rules = await getRules();
    return CaptureConfig(
      isEnabled: isEnabled,
      notifyOnSuccess: notifyOnSuccess,
      defaultCategoryId: defaultCategoryId,
      globalKeywords: globalKeywords,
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

  Future<GlobalKeywordPolicy> getGlobalKeywords() async {
    final bodyKeywords = await _loadKeywordList(
      key: _keyGlobalBodyKeywords,
      defaults: defaultGlobalBodyKeywords,
    );
    final excludeKeywords = await _loadKeywordList(
      key: _keyGlobalExcludeKeywords,
      defaults: defaultGlobalExcludeKeywords,
    );
    return GlobalKeywordPolicy(
      bodyKeywords: bodyKeywords,
      excludeKeywords: excludeKeywords,
    );
  }

  Future<void> saveGlobalBodyKeywords(List<String> keywords) async {
    final normalized = GlobalKeywordPolicy.normalizeKeywords(keywords);
    await _prefs.setString(_keyGlobalBodyKeywords, jsonEncode(normalized));
  }

  Future<void> saveGlobalExcludeKeywords(List<String> keywords) async {
    final normalized = GlobalKeywordPolicy.normalizeKeywords(keywords);
    await _prefs.setString(_keyGlobalExcludeKeywords, jsonEncode(normalized));
  }

  Future<void> resetGlobalKeywords() async {
    await saveGlobalBodyKeywords(defaultGlobalBodyKeywords);
    await saveGlobalExcludeKeywords(defaultGlobalExcludeKeywords);
  }

  Future<List<CaptureRule>> getRules() async {
    final jsonStr = _prefs.getString(_keyRulesV2);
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
    await _prefs.setString(_keyRulesV2, jsonEncode(payload));
  }

  Future<void> resetToDefaultRules() async {
    await _prefs.remove(_keyRulesV2);
    await saveRules(List<CaptureRule>.from(defaultCaptureRules));
    await resetGlobalKeywords();
  }

  Future<Map<String, dynamic>> exportState() async {
    final globalKeywords = await getGlobalKeywords();
    final rules = await getRules();
    return {
      'enabled': _prefs.getBool(_keyEnabled) ?? true,
      'notify_on_success': _prefs.getBool(_keyNotifyOnSuccess) ?? true,
      'default_category_id': _prefs.getString(_keyDefaultCategoryId),
      'global_body_keywords': globalKeywords.bodyKeywords,
      'global_exclude_keywords': globalKeywords.excludeKeywords,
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
    if (state['global_body_keywords'] is List) {
      await saveGlobalBodyKeywords(
        (state['global_body_keywords'] as List<dynamic>)
            .whereType<String>()
            .toList(),
      );
    }
    if (state['global_exclude_keywords'] is List) {
      await saveGlobalExcludeKeywords(
        (state['global_exclude_keywords'] as List<dynamic>)
            .whereType<String>()
            .toList(),
      );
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

  Future<List<String>> _loadKeywordList({
    required String key,
    required List<String> defaults,
  }) async {
    final raw = _prefs.getString(key);
    if (raw == null) {
      final normalized = GlobalKeywordPolicy.normalizeKeywords(defaults);
      await _prefs.setString(key, jsonEncode(normalized));
      return normalized;
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return GlobalKeywordPolicy.normalizeKeywords(
        decoded.whereType<String>(),
      );
    } catch (_) {
      final normalized = GlobalKeywordPolicy.normalizeKeywords(defaults);
      await _prefs.setString(key, jsonEncode(normalized));
      return normalized;
    }
  }
}
