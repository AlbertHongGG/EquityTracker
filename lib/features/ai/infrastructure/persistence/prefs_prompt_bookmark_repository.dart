import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/features/ai/domain/entities/prompt_bookmark.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_prompt_bookmark_repository.dart';

/// 基於 SharedPreferences 的 AI 書籤儲存實作
///
/// 嚴格區分「首次未初始化 (`null`) → 載入高頻預設書籤」與
/// 「使用者主動刪空 (`[]`) → 維持空清單不復活」。
class PrefsPromptBookmarkRepository implements IPromptBookmarkRepository {
  static const String _storageKey = 'ai_prompt_bookmarks_v1';

  static final List<PromptBookmark> defaultBookmarks = List.unmodifiable([
    PromptBookmark(
      id: 'default_reclassify_receipts',
      content: '幫我把發票類別重新整理',
      createdAt: DateTime(2026, 1, 1),
    ),
    PromptBookmark(
      id: 'default_normalize_receipt_titles',
      content: '幫我把發票店名修正',
      createdAt: DateTime(2026, 1, 1),
    ),
  ]);

  final SharedPreferences _prefs;

  PrefsPromptBookmarkRepository(this._prefs);

  @override
  List<PromptBookmark> loadBookmarks() {
    final raw = _prefs.getString(_storageKey);
    if (raw == null) {
      // 首次載入初始化預設書籤（同步寫入以確保後續刪空行為一致）
      saveBookmarks(defaultBookmarks);
      return List<PromptBookmark>.unmodifiable(defaultBookmarks);
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <PromptBookmark>[];
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) continue;
        final parsed = PromptBookmark.tryFromJson(entry);
        if (parsed != null) items.add(parsed);
      }
      return List<PromptBookmark>.unmodifiable(items);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveBookmarks(List<PromptBookmark> bookmarks) async {
    final payload = bookmarks.map((b) => b.toJson()).toList(growable: false);
    await _prefs.setString(_storageKey, jsonEncode(payload));
  }

  @override
  Future<List<PromptBookmark>> resetToDefaults() async {
    await saveBookmarks(defaultBookmarks);
    return List<PromptBookmark>.unmodifiable(defaultBookmarks);
  }
}
