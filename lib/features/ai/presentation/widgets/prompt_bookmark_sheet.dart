import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/features/ai/domain/entities/prompt_bookmark.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/prompt_bookmark_controller.dart';

/// 開啟 AI 常用書籤抽屜（對齊 Tester `TesterTemplateBottomSheet` 結構）
Future<void> showPromptBookmarkSheet({
  required BuildContext context,
  required String currentDraftText,
  required ValueChanged<String> onSelectBookmark,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => PromptBookmarkSheet(
      currentDraftText: currentDraftText,
      onSelectBookmark: onSelectBookmark,
    ),
  );
}

class PromptBookmarkSheet extends ConsumerStatefulWidget {
  final String currentDraftText;
  final ValueChanged<String> onSelectBookmark;

  const PromptBookmarkSheet({
    super.key,
    required this.currentDraftText,
    required this.onSelectBookmark,
  });

  @override
  ConsumerState<PromptBookmarkSheet> createState() =>
      _PromptBookmarkSheetState();
}

class _PromptBookmarkSheetState extends ConsumerState<PromptBookmarkSheet> {
  bool _showManualComposer = false;
  final TextEditingController _manualController = TextEditingController();
  final FocusNode _manualFocusNode = FocusNode();

  @override
  void dispose() {
    _manualController.dispose();
    _manualFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleAddButtonTap() async {
    final draft = widget.currentDraftText.trim();
    if (draft.isNotEmpty) {
      final result = await ref
          .read(promptBookmarkControllerProvider.notifier)
          .addBookmark(draft);
      if (!mounted) return;
      _notifyAddResult(result);
      return;
    }

    setState(() {
      _showManualComposer = !_showManualComposer;
    });
    if (_showManualComposer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _manualFocusNode.requestFocus();
      });
    }
  }

  Future<void> _submitManualBookmark() async {
    final text = _manualController.text.trim();
    if (text.isEmpty) return;

    final result = await ref
        .read(promptBookmarkControllerProvider.notifier)
        .addBookmark(text);
    if (!mounted) return;

    _manualController.clear();
    setState(() => _showManualComposer = false);
    _notifyAddResult(result);
  }

  void _notifyAddResult(BookmarkAddResult result) {
    final notifier = ref.read(inAppNotificationServiceProvider);
    switch (result) {
      case BookmarkAddResult.added:
        notifier.showSuccess('已加入常用書籤');
      case BookmarkAddResult.movedToTop:
        notifier.showInfo('書籤已存在，已移至最上方');
      case BookmarkAddResult.emptyRejected:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookmarks = ref.watch(promptBookmarkControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final sheetBg = isDark ? AppColors.surfaceDark : Colors.white;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.68;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: Container(
        height: maxHeight,
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 12),
              const LensWiseSheetHandle(),
              const SizedBox(height: 14),

              // 固定頂部標題列：左側書籤圖示＋標題，右側「＋」新增按鈕
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bookmarks_outlined,
                          size: 20,
                          color: primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '常用書籤',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                      ],
                    ),
                    Tooltip(
                      message: widget.currentDraftText.trim().isNotEmpty
                          ? '將目前輸入內容存為書籤'
                          : '新增書籤',
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Material(
                          color: primary.withValues(alpha: isDark ? 0.22 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _handleAddButtonTap,
                            child: Icon(
                              _showManualComposer
                                  ? Icons.close_rounded
                                  : Icons.add_rounded,
                              size: 20,
                              color: primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 當輸入框無草稿時，點 ＋ 展開之內嵌新增列
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: _showManualComposer
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _manualController,
                                focusNode: _manualFocusNode,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _submitManualBookmark(),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark
                                      ? AppColors.textPrimaryDark
                                      : AppColors.textPrimaryLight,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: '輸入常用指令...',
                                  hintStyle: TextStyle(
                                    fontSize: 13.5,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black38,
                                  ),
                                  filled: true,
                                  fillColor: isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: isDark
                                          ? Colors.white12
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: isDark
                                          ? Colors.white12
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 38,
                              height: 38,
                              child: Material(
                                color: primary,
                                borderRadius: BorderRadius.circular(10),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: _submitManualBookmark,
                                  child: const Icon(
                                    Icons.check_rounded,
                                    size: 20,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              const SizedBox(height: 10),

              // 獨立捲動書籤清單
              Expanded(
                child: bookmarks.isEmpty
                    ? _buildEmptyState(isDark)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: bookmarks.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _BookmarkTile(
                          bookmark: bookmarks[index],
                          isDark: isDark,
                          onSelect: () {
                            widget.onSelectBookmark(bookmarks[index].content);
                            Navigator.of(context).pop();
                          },
                          onDelete: () {
                            ref
                                .read(promptBookmarkControllerProvider.notifier)
                                .deleteBookmark(bookmarks[index].id);
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    final secondary =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bookmark_border_rounded,
              size: 42,
              color: secondary.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 10),
            Text(
              '尚無常用書籤',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: secondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '在輸入框打好內容後，點右上角 ＋ 即可一鍵收藏',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: secondary.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookmarkTile extends StatelessWidget {
  final PromptBookmark bookmark;
  final bool isDark;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  const _BookmarkTile({
    required this.bookmark,
    required this.isDark,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE2E8F0);
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final deleteColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  bookmark.content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: '刪除書籤',
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: deleteColor.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
