/// 進度計算模式：區分全量差異對帳與增量雙向同步。
enum SyncProgressMode {
  reconcileAll,
  incrementalSync,
}

/// 純函式進度計算器：依階段動態計算 `0.0 ~ 1.0` 進度。
class SyncProgressCalculator {
  final SyncProgressMode mode;
  final bool hasPendingPush;

  const SyncProgressCalculator({
    required this.mode,
    this.hasPendingPush = false,
  });

  double forReconcileFetch(int fetchedCount) {
    final ratio = (fetchedCount / 2000).clamp(0.0, 1.0);
    return 0.15 * ratio;
  }

  double forReconcileApply({required int completed, required int total}) {
    if (total <= 0) return 1.0;
    final ratio = (completed / total).clamp(0.0, 1.0);
    return 0.15 + 0.85 * ratio;
  }

  double forPush({required int completed, required int total}) {
    if (total <= 0) return 0.0;
    return 0.60 * (completed / total).clamp(0.0, 1.0);
  }

  double forPullFetch(int fetchedCount) {
    final base = hasPendingPush ? 0.60 : 0.0;
    final span = hasPendingPush ? 0.25 : 0.70;
    return base + span * (fetchedCount / 2000).clamp(0.0, 1.0);
  }

  double forLocalWrite() => hasPendingPush ? 0.90 : 0.75;

  double forFinalizing() => 0.97;
}
