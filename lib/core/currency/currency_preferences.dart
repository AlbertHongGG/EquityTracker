import 'package:flutter/foundation.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';

/// 不可變的貨幣偏好值物件（Single Source of Truth）。
///
/// 維護核心不變量：
/// 1. [primaryCode] 必為 [CurrencyRegistry] 支援的正規化大寫代碼。
/// 2. [enabledCodes] 必不含重複或無效代碼，且 [primaryCode] 永遠置頂於第一位。
@immutable
class CurrencyPreferences {
  final String primaryCode;
  final List<String> enabledCodes;

  const CurrencyPreferences._({
    required this.primaryCode,
    required this.enabledCodes,
  });

  factory CurrencyPreferences.defaults() {
    return CurrencyPreferences.create(
      primaryCode: CurrencyRegistry.defaultPrimaryCode,
      enabledCodes: CurrencyRegistry.defaultEnabledCodes,
    );
  }

  factory CurrencyPreferences.create({
    String? primaryCode,
    Iterable<String>? enabledCodes,
  }) {
    final resolvedPrimary =
        CurrencyRegistry.tryOf(primaryCode)?.code ??
        CurrencyRegistry.defaultPrimaryCode;

    final sourceCodes = enabledCodes ?? CurrencyRegistry.defaultEnabledCodes;
    final normalized = <String>[resolvedPrimary];

    for (final raw in sourceCodes) {
      final resolved = CurrencyRegistry.tryOf(raw)?.code;
      if (resolved != null && !normalized.contains(resolved)) {
        normalized.add(resolved);
      }
    }

    return CurrencyPreferences._(
      primaryCode: resolvedPrimary,
      enabledCodes: List.unmodifiable(normalized),
    );
  }

  Currency get primaryCurrency => CurrencyRegistry.of(primaryCode);

  bool isPrimary(String code) =>
      CurrencyRegistry.normalizeCode(code) == primaryCode;

  bool isEnabled(String code) =>
      enabledCodes.contains(CurrencyRegistry.normalizeCode(code));

  /// 精簡摘要文案，例如：`TWD · JPY, USD`（僅主幣別時為 `TWD`）。
  String get summaryLabel {
    final secondary = enabledCodes.where((c) => c != primaryCode).toList();
    if (secondary.isEmpty) return primaryCode;
    return '$primaryCode · ${secondary.join(', ')}';
  }

  /// 切換主幣別並確保其自動啟用且置頂於第一位。
  CurrencyPreferences selectPrimary(String code) {
    final target = CurrencyRegistry.of(code).code;
    if (target == primaryCode) return this;

    final nextEnabled = <String>[
      target,
      ...enabledCodes.where((c) => c != target),
    ];
    return CurrencyPreferences._(
      primaryCode: target,
      enabledCodes: List.unmodifiable(nextEnabled),
    );
  }

  /// 開啟或關閉指定幣別；主幣別永遠保持啟用。
  CurrencyPreferences setEnabled(String code, bool enabled) {
    final target = CurrencyRegistry.of(code).code;
    if (target == primaryCode) return this;

    final nextEnabled = enabled
        ? (enabledCodes.contains(target)
              ? enabledCodes
              : [...enabledCodes, target])
        : enabledCodes.where((c) => c != target).toList();

    return CurrencyPreferences._(
      primaryCode: primaryCode,
      enabledCodes: List.unmodifiable(nextEnabled),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyPreferences &&
          runtimeType == other.runtimeType &&
          primaryCode == other.primaryCode &&
          listEquals(enabledCodes, other.enabledCodes);

  @override
  int get hashCode => Object.hash(primaryCode, Object.hashAll(enabledCodes));
}
