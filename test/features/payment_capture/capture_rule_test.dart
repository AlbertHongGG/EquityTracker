import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/match_policy.dart';

void main() {
  group('CaptureRule & Default Rules Tests', () {
    test('CaptureRule serializes and deserializes strictly with MatchPolicy', () {
      const rule = CaptureRule(
        id: 'test_rule',
        name: '測試銀行',
        matchPolicy: MatchPolicy.packageAndTitle,
        packageNames: ['com.example.bank'],
        titleKeywords: ['測試'],
        bodyKeywords: ['消費'],
        excludeKeywords: ['驗證碼'],
        transactionTitle: '測試銀行刷卡',
        categoryId: 'cat_1',
        currencyCode: 'JPY',
        isEnabled: false,
        isPreset: false,
      );

      final json = rule.toJson();
      expect(json['matchPolicy'], equals('packageAndTitle'));
      expect(json['isEnabled'], isFalse);
      expect(json['isPreset'], isFalse);

      final parsed = CaptureRule.fromJson(json);
      expect(parsed.id, equals('test_rule'));
      expect(parsed.matchPolicy, equals(MatchPolicy.packageAndTitle));
      expect(parsed.transactionTitle, equals('測試銀行刷卡'));
      expect(parsed.categoryId, equals('cat_1'));
      expect(parsed.currencyCode, equals('JPY'));
      expect(parsed.isEnabled, isFalse);
      expect(parsed.isPreset, isFalse);
    });

    test('Default rules are valid and LINE Pay enforces packageAndTitle', () {
      expect(defaultGlobalBodyKeywords, isNotEmpty);
      expect(defaultGlobalExcludeKeywords, isNotEmpty);
      expect(defaultCaptureRules, isNotEmpty);
      for (final rule in defaultCaptureRules) {
        expect(rule.id, isNotEmpty);
        expect(rule.name, isNotEmpty);
        expect(rule.packageNames, isNotEmpty);
        expect(rule.titleKeywords, isNotEmpty);
        expect(rule.transactionTitle, isNotEmpty);
        expect(rule.isEnabled, isTrue);
        expect(rule.isPreset, isTrue);
      }

      final linePay = defaultCaptureRules.firstWhere((r) => r.id == 'preset_linepay');
      expect(linePay.matchPolicy, equals(MatchPolicy.packageAndTitle));
    });
  });
}
