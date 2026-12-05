import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/payment_capture/application/payment_capture_bridge.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/presentation/providers/payment_capture_providers.dart';

class _FakePaymentCaptureBridge extends PaymentCaptureBridge {
  bool granted;
  _FakePaymentCaptureBridge({required this.granted});

  @override
  Future<bool> isPermissionGranted() async => granted;
}

class _FakeCategoryRepository extends CategoryRepository {
  final List<CategoryModel> items;
  _FakeCategoryRepository(this.items);

  @override
  Future<List<CategoryModel>> getCategories() async => items;
}

void main() {
  group('PaymentCaptureState SSOT & Notifier Tests', () {
    test('isActive is true only when both isEnabled and isPermissionGranted are true', () {
      expect(const PaymentCaptureState(isEnabled: true, isPermissionGranted: false).isActive, isFalse);
      expect(const PaymentCaptureState(isEnabled: false, isPermissionGranted: true).isActive, isFalse);
      expect(const PaymentCaptureState(isEnabled: true, isPermissionGranted: true).isActive, isTrue);
      expect(const PaymentCaptureState(isEnabled: false, isPermissionGranted: false).isActive, isFalse);
    });

    test('Notifier materializes defaultCategoryId and supports safe rule CRUD', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeBridge = _FakePaymentCaptureBridge(granted: true);
      final fakeCategories = _FakeCategoryRepository(const [
        CategoryModel(
          id: 'cat_food',
          name: '伙食',
          iconCodePoint: 0,
          colorValue: 0xFF000000,
          type: TransactionType.expense,
        ),
        CategoryModel(
          id: 'cat_cc',
          name: '信用卡',
          iconCodePoint: 0,
          colorValue: 0xFF000000,
          type: TransactionType.expense,
        ),
      ]);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          paymentCaptureBridgeProvider.overrideWithValue(fakeBridge),
          categoryRepositoryProvider.overrideWithValue(fakeCategories),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(paymentCaptureNotifierProvider.future);
      expect(initial.isActive, isTrue);
      expect(initial.rules, isNotEmpty);
      expect(initial.defaultCategoryId, 'cat_cc');
      expect(prefs.getString('payment_capture_default_category_id'), 'cat_cc');

      final notifier = container.read(paymentCaptureNotifierProvider.notifier);
      const customRule = CaptureRule(
        id: 'custom_1',
        name: 'Custom Bank',
        packageNames: ['com.custom.bank'],
        titleKeywords: ['Custom'],
        transactionTitle: 'Custom Card',
        isPreset: false,
      );

      await notifier.saveRule(customRule);
      expect(
        container.read(paymentCaptureNotifierProvider).value!.rules.any((r) => r.id == 'custom_1'),
        isTrue,
      );

      await notifier.toggleRule('custom_1', false);
      final toggled = container
          .read(paymentCaptureNotifierProvider)
          .value!
          .rules
          .firstWhere((r) => r.id == 'custom_1');
      expect(toggled.isEnabled, isFalse);

      await notifier.deleteRule('custom_1');
      expect(
        container.read(paymentCaptureNotifierProvider).value!.rules.any((r) => r.id == 'custom_1'),
        isFalse,
      );
    });
  });
}
