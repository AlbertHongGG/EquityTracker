import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/payment_capture/domain/services/capture_default_category_resolver.dart';

void main() {
  CategoryModel cat(
    String id,
    String name, {
    TransactionType type = TransactionType.expense,
    bool isEnabled = true,
  }) {
    return CategoryModel(
      id: id,
      name: name,
      iconCodePoint: 0,
      colorValue: 0xFF000000,
      type: type,
      isEnabled: isEnabled,
    );
  }

  group('CaptureDefaultCategoryResolver', () {
    test('keeps currentCategoryId when it exists and is enabled expense', () {
      final categories = [
        cat('food', '伙食'),
        cat('cc', '信用卡'),
        cat('other', '其他'),
      ];
      expect(
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(categories, 'food'),
        'food',
      );
    });

    test('heals null or disabled/missing ID by preferring 信用卡 then 其他 then first enabled expense', () {
      final withCreditCard = [
        cat('food', '伙食'),
        cat('cc', '信用卡'),
        cat('other', '其他'),
      ];
      expect(
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(withCreditCard, null),
        'cc',
      );
      expect(
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(withCreditCard, 'deleted_id'),
        'cc',
      );

      final withoutCreditCard = [
        cat('food', '伙食'),
        cat('cc', '信用卡', isEnabled: false),
        cat('other', '其他'),
      ];
      expect(
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(withoutCreditCard, 'cc'),
        'other',
      );

      final fallbackFirst = [
        cat('inc', '薪水', type: TransactionType.income),
        cat('food', '伙食'),
      ];
      expect(
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(fallbackFirst, null),
        'food',
      );
    });
  });
}
