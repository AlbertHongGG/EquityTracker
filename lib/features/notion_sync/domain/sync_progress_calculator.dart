/// 進度計算模式：區分純補齊推送與完整雙向同步。
enum SyncProgressMode {
  backfillOnly,
  fullSync,
}

/// 純函式進度計算器：依階段與是否有待推播資料動態計算 `0.0 ~ 1.0` 進度。
class SyncProgressCalculator {
  final SyncProgressMode mode;
  final bool hasPendingPush;

  const SyncProgressCalculator({
    required this.mode,
    required this.hasPendingPush,
  });

  double forPush({required int completed, required int total}) {
    if (total <= 0) return mode == SyncProgressMode.backfillOnly ? 1.0 : 0.0;
    final ratio = (completed / total).clamp(0.0, 1.0);
    return mode == SyncProgressMode.backfillOnly ? ratio : 0.80 * ratio;
  }

  double forPullFetch(int fetchedCount) {
    final base = _pullStart;
    final span = mode == SyncProgressMode.fullSync && hasPendingPush ? 0.12 : 0.70;
    final ratio = (fetchedCount / 2000).clamp(0.0, 1.0);
    return base + span * ratio;
  }

  double forLocalWrite() {
    if (mode == SyncProgressMode.backfillOnly) return 1.0;
    return hasPendingPush ? 0.92 : 0.75;
  }

  double forFinalizing() {
    if (mode == SyncProgressMode.backfillOnly) return 1.0;
    return 0.97;
  }

  double get _pullStart =>
      mode == SyncProgressMode.fullSync && hasPendingPush ? 0.80 : 0.0;
}
