import 'package:equity_tracker/core/currency/currency_registry.dart';

/// AI 模組共用之寬鬆 JSON 型別安全解析工具 (Pure Static Utility)
///
/// 集中處理 LLM 輸出常見之型別漂移（數字以字串表示、空白字串、日期字串等），
/// 避免各 Agent Model 重複實作並導致行為分歧。
class AiJsonParsers {
  const AiJsonParsers._();

  static int? parseInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static num? parseNum(dynamic raw) {
    if (raw is num) return raw;
    if (raw is String) return num.tryParse(raw.trim());
    return null;
  }

  static String? parseNonEmptyString(dynamic raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? parseCurrencyCode(dynamic raw) {
    final trimmed = parseNonEmptyString(raw);
    if (trimmed == null) return null;
    return CurrencyRegistry.normalizeCode(trimmed);
  }

  static DateTime? parseDate(dynamic raw) {
    final trimmed = parseNonEmptyString(raw);
    if (trimmed == null) return null;
    return DateTime.tryParse(trimmed);
  }

  /// 解析查詢區間日期邊界：純日期字串依 [isEndOfDay] 補齊 00:00:00 或 23:59:59.999
  static DateTime? parseDateBoundary(dynamic raw, {required bool isEndOfDay}) {
    final trimmed = parseNonEmptyString(raw);
    if (trimmed == null) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final isDateOnly = !trimmed.contains('T') && !trimmed.contains(' ');
    if (isDateOnly) {
      return isEndOfDay
          ? DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59, 999)
          : DateTime(parsed.year, parsed.month, parsed.day, 0, 0, 0);
    }
    return parsed;
  }

  static List<String>? parseStringList(dynamic raw) {
    if (raw is! List) return null;
    return raw
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }
}
