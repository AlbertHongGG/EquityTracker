import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/payment_capture/application/payment_capture_bridge.dart';
import 'package:equity_tracker/features/payment_capture/application/payment_capture_coordinator.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/simulated_notification.dart';
import 'package:equity_tracker/features/payment_capture/domain/services/capture_default_category_resolver.dart';

final paymentCaptureBridgeProvider = Provider<PaymentCaptureBridge>((ref) {
  return PaymentCaptureBridge();
});

final paymentCaptureCoordinatorProvider =
    Provider<PaymentCaptureCoordinator>((ref) {
  final repo = ref.watch(paymentCaptureRepositoryProvider);
  final bridge = ref.watch(paymentCaptureBridgeProvider);
  return PaymentCaptureCoordinator(ref, repo, bridge);
});

class PaymentCaptureState {
  final bool isPermissionGranted;
  final bool isEnabled;
  final bool notifyOnSuccess;
  final String? defaultCategoryId;
  final GlobalKeywordPolicy globalKeywords;
  final List<CaptureRule> rules;

  const PaymentCaptureState({
    this.isPermissionGranted = false,
    this.isEnabled = true,
    this.notifyOnSuccess = true,
    this.defaultCategoryId,
    this.globalKeywords = const GlobalKeywordPolicy(),
    this.rules = const [],
  });

  /// Effective active state: requires both OS notification permission and user toggle.
  bool get isActive => isEnabled && isPermissionGranted;

  PaymentCaptureState copyWith({
    bool? isPermissionGranted,
    bool? isEnabled,
    bool? notifyOnSuccess,
    String? defaultCategoryId,
    bool clearDefaultCategory = false,
    GlobalKeywordPolicy? globalKeywords,
    List<CaptureRule>? rules,
  }) {
    return PaymentCaptureState(
      isPermissionGranted: isPermissionGranted ?? this.isPermissionGranted,
      isEnabled: isEnabled ?? this.isEnabled,
      notifyOnSuccess: notifyOnSuccess ?? this.notifyOnSuccess,
      defaultCategoryId: clearDefaultCategory
          ? null
          : (defaultCategoryId ?? this.defaultCategoryId),
      globalKeywords: globalKeywords ?? this.globalKeywords,
      rules: rules ?? this.rules,
    );
  }
}

class PaymentCaptureNotifier extends AsyncNotifier<PaymentCaptureState> {
  bool _pendingEnableOnGrant = false;

  @override
  Future<PaymentCaptureState> build() async {
    final bridge = ref.read(paymentCaptureBridgeProvider);
    final repo = ref.read(paymentCaptureRepositoryProvider);
    final categoryRepo = ref.read(categoryRepositoryProvider);

    final isGranted = await bridge.isPermissionGranted();
    final config = await repo.loadConfig();
    final categories = await categoryRepo.getCategories();

    final resolvedDefaultCatId =
        CaptureDefaultCategoryResolver.resolveDefaultCategoryId(
      categories,
      config.defaultCategoryId,
    );
    if (resolvedDefaultCatId != null &&
        resolvedDefaultCatId != config.defaultCategoryId) {
      await repo.setDefaultCategoryId(resolvedDefaultCatId);
    }

    return PaymentCaptureState(
      isPermissionGranted: isGranted,
      isEnabled: config.isEnabled,
      notifyOnSuccess: config.notifyOnSuccess,
      defaultCategoryId: resolvedDefaultCatId ?? config.defaultCategoryId,
      globalKeywords: config.globalKeywords,
      rules: config.rules,
    );
  }

  void _mutateState(PaymentCaptureState Function(PaymentCaptureState) update) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(update(current));
  }

  Future<void> checkPermission() async {
    final bridge = ref.read(paymentCaptureBridgeProvider);
    final repo = ref.read(paymentCaptureRepositoryProvider);
    final isGranted = await bridge.isPermissionGranted();

    final current = state.value;
    if (current == null) return;

    var targetEnabled = current.isEnabled;
    if (isGranted && _pendingEnableOnGrant) {
      _pendingEnableOnGrant = false;
      targetEnabled = true;
      await repo.setEnabled(true);
    }

    _mutateState(
      (s) => s.copyWith(
        isPermissionGranted: isGranted,
        isEnabled: targetEnabled,
      ),
    );
  }

  Future<void> requestPermissionForEnabling() async {
    _pendingEnableOnGrant = true;
    await ref.read(paymentCaptureBridgeProvider).openPermissionSettings();
  }

  Future<void> toggleEnabled(bool enabled) async {
    await ref.read(paymentCaptureRepositoryProvider).setEnabled(enabled);
    _mutateState((s) => s.copyWith(isEnabled: enabled));
  }

  Future<void> toggleNotifyOnSuccess(bool notify) async {
    await ref.read(paymentCaptureRepositoryProvider).setNotifyOnSuccess(notify);
    _mutateState((s) => s.copyWith(notifyOnSuccess: notify));
  }

  Future<void> setDefaultCategoryId(String? categoryId) async {
    await ref
        .read(paymentCaptureRepositoryProvider)
        .setDefaultCategoryId(categoryId);
    _mutateState(
      (s) => s.copyWith(
        defaultCategoryId: categoryId,
        clearDefaultCategory: categoryId == null,
      ),
    );
  }

  Future<void> toggleRule(String ruleId, bool isEnabled) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.rules
        .map((r) => r.id == ruleId ? r.copyWith(isEnabled: isEnabled) : r)
        .toList();

    await ref.read(paymentCaptureRepositoryProvider).saveRules(updated);
    _mutateState((s) => s.copyWith(rules: updated));
  }

  Future<void> saveRule(CaptureRule rule) async {
    final current = state.value;
    if (current == null) return;

    final updated = List<CaptureRule>.from(current.rules);
    final index = updated.indexWhere((r) => r.id == rule.id);
    if (index >= 0) {
      updated[index] = rule;
    } else {
      updated.add(rule);
    }

    await ref.read(paymentCaptureRepositoryProvider).saveRules(updated);
    _mutateState((s) => s.copyWith(rules: updated));
  }

  Future<void> deleteRule(String ruleId) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.rules.where((r) => r.id != ruleId).toList();
    await ref.read(paymentCaptureRepositoryProvider).saveRules(updated);
    _mutateState((s) => s.copyWith(rules: updated));
  }

  Future<void> updateGlobalBodyKeywords(List<String> keywords) async {
    final normalized = GlobalKeywordPolicy.normalizeKeywords(keywords);
    await ref
        .read(paymentCaptureRepositoryProvider)
        .saveGlobalBodyKeywords(normalized);
    _mutateState(
      (s) => s.copyWith(
        globalKeywords: s.globalKeywords.copyWith(bodyKeywords: normalized),
      ),
    );
  }

  Future<void> updateGlobalExcludeKeywords(List<String> keywords) async {
    final normalized = GlobalKeywordPolicy.normalizeKeywords(keywords);
    await ref
        .read(paymentCaptureRepositoryProvider)
        .saveGlobalExcludeKeywords(normalized);
    _mutateState(
      (s) => s.copyWith(
        globalKeywords: s.globalKeywords.copyWith(excludeKeywords: normalized),
      ),
    );
  }

  Future<void> resetToDefaults() async {
    final repo = ref.read(paymentCaptureRepositoryProvider);
    await repo.resetToDefaults();
    final freshRules = await repo.getRules();
    final freshGlobal = await repo.getGlobalKeywords();
    _mutateState(
      (s) => s.copyWith(rules: freshRules, globalKeywords: freshGlobal),
    );
  }

  Future<bool> simulateNotification(SimulatedNotification notification) {
    return ref
        .read(paymentCaptureBridgeProvider)
        .simulateNotification(notification);
  }
}

final paymentCaptureNotifierProvider =
    AsyncNotifierProvider<PaymentCaptureNotifier, PaymentCaptureState>(
  PaymentCaptureNotifier.new,
);
