/// Notion API 專用的時區感知日期編解碼器。
///
/// Notion API 對於無時區偏移的 ISO-8601 時間一律視為 UTC，因此：
/// - 寫入交易時間（Date Property）必須明確帶上本地時區偏移（RFC 3339，如 `+08:00`）。
/// - 增量同步游標（`created_time` filter / `lastSyncTime`）統一使用 UTC（結尾含 `Z`）。
class NotionDateCodec {
  const NotionDateCodec._();

  /// 將本地（或 UTC）DateTime 轉為帶明確時區偏移的 RFC 3339 字串。
  /// 例如台北時間 `2026-11-11 16:35:00` -> `2026-11-11T16:35:00.000+08:00`。
  static String formatLocalDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final absMinutes = offset.inMinutes.abs();
    final offsetHours = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final offsetMinutes = (absMinutes % 60).toString().padLeft(2, '0');

    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    final millis = local.millisecond.toString().padLeft(3, '0');

    return '$year-$month-${day}T$hour:$minute:$second.$millis$sign$offsetHours:$offsetMinutes';
  }

  /// 將時間統一轉為 UTC ISO-8601（結尾含 `Z`），供 `lastSyncTime` 與 Notion `created_time` 篩選使用。
  static String formatUtcCursor(DateTime dateTime) {
    return dateTime.toUtc().toIso8601String();
  }

  /// 解析 Notion 回傳的日期字串（含時區偏移或純日期）並轉為本地 DateTime。
  static DateTime parseNotionDateToLocal(String raw) {
    return DateTime.parse(raw).toLocal();
  }
}
