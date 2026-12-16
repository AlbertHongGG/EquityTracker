import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/features/payment_capture/data/default_capture_rules.dart';
import 'package:equity_tracker/features/payment_capture/data/payment_capture_repository.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';

void main() {
  group('PaymentCaptureRepository Global Keywords & v2 Rules Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('首次載入初始化預設全域關鍵字，且預設銀行規則不含重複共用字', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PaymentCaptureRepository(prefs);

      final config = await repo.loadConfig();

      expect(config.globalKeywords.bodyKeywords, defaultGlobalBodyKeywords);
      expect(
        config.globalKeywords.excludeKeywords,
        defaultGlobalExcludeKeywords,
      );
      expect(config.rules, isNotEmpty);

      final esun = config.rules.firstWhere((r) => r.id == 'preset_esun');
      expect(esun.bodyKeywords, isEmpty);
      expect(esun.excludeKeywords, isEmpty);

      final linePay = config.rules.firstWhere((r) => r.id == 'preset_linepay');
      expect(linePay.bodyKeywords, ['扣款成功', '付款完成']);
      expect(linePay.excludeKeywords, isEmpty);
    });

    test('全域關鍵字儲存自動去重與正規化，並支援完整匯出／匯入還原', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PaymentCaptureRepository(prefs);

      await repo.saveGlobalBodyKeywords([' 消費 ', 'TWD', 'twd', '', '元']);
      await repo.saveGlobalExcludeKeywords(['驗證碼', 'OTP', 'otp', '元']);

      final exported = await repo.exportState();
      expect(exported['global_body_keywords'], ['消費', 'TWD', '元']);
      expect(exported['global_exclude_keywords'], ['驗證碼', 'OTP', '元']);

      // 清空後重新匯入驗證
      SharedPreferences.setMockInitialValues({});
      final freshPrefs = await SharedPreferences.getInstance();
      final freshRepo = PaymentCaptureRepository(freshPrefs);
      await freshRepo.importState(exported);

      final restored = await freshRepo.getGlobalKeywords();
      expect(restored.bodyKeywords, ['消費', 'TWD', '元']);
      expect(restored.excludeKeywords, ['驗證碼', 'OTP', '元']);
    });

    test('GlobalKeywordPolicy.parseCommaSeparated 支援半形與全形逗號並去重', () {
      final parsed = GlobalKeywordPolicy.parseCommaSeparated(
        '元, 消費，刷卡 , 消費,  ',
      );
      expect(parsed, ['元', '消費', '刷卡']);
    });
  });
}
