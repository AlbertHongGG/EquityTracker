import 'package:flutter/material.dart';

/// 模組化輕量 Markdown 渲染器（1:1 對齊 LensWiseMarkdown 視覺與語法規範）
///
/// 支援：
/// - 階層式標題 (`# H1`, `## H2`, `### H3`)
/// - 引用區塊 (`> Blockquote`)，左側品牌色豎條與淺底反白
/// - 無序清單 (`- ` / `* `) 與有序清單 (`1. 2. 3.`)
/// - 程式碼區塊 (```` ```code``` ````) 與行內碼 (`` `code` ``)
/// - 粗體 (`**text**`) 與斜體 (`*text*`) 行內語意解析
class AiMarkdownText extends StatelessWidget {
  final String content;
  final bool isDark;

  const AiMarkdownText({
    super.key,
    required this.content,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final normalTextColor =
        isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1F2937);
    final codeBgColor =
        isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF1F5F9);
    final codeBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);

    final lines = content.split('\n');
    final children = <Widget>[];
    var inCodeBlock = false;
    final codeBuffer = StringBuffer();

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();

      if (trimmed.startsWith('```')) {
        if (inCodeBlock) {
          children.add(
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: codeBgColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: codeBorderColor),
              ),
              child: Text(
                codeBuffer.toString().trimRight(),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.4,
                  color: isDark
                      ? const Color(0xFFE5C07B)
                      : const Color(0xFF6B21A8),
                ),
              ),
            ),
          );
          codeBuffer.clear();
          inCodeBlock = false;
        } else {
          inCodeBlock = true;
        }
        continue;
      }

      if (inCodeBlock) {
        codeBuffer.writeln(rawLine);
        continue;
      }

      if (trimmed.startsWith('# ')) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              trimmed.substring(2).trim(),
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: primaryColor,
                height: 1.3,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('## ')) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              trimmed.substring(3).trim(),
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : primaryColor,
                height: 1.35,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('### ')) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 3),
            child: Text(
              trimmed.substring(4).trim(),
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.95)
                    : const Color(0xFF111827),
                height: 1.4,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('> ')) {
        children.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: isDark ? 0.12 : 0.08),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 3.5,
                  height: 20,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildInlineRichText(
                    trimmed.substring(2).trim(),
                    normalColor: normalTextColor,
                    fontSize: 14,
                    lineHeight: 1.45,
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        final bulletText = trimmed.substring(2).trim();
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 8, right: 10),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: _buildInlineRichText(
                    bulletText,
                    normalColor: normalTextColor,
                    fontSize: 14.5,
                    lineHeight: 1.5,
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (RegExp(r'^\d+\.\s+').hasMatch(trimmed)) {
        final dotIdx = trimmed.indexOf('.');
        final prefix = trimmed.substring(0, dotIdx);
        final body = trimmed.substring(dotIdx + 1).trim();
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 1),
                  child: Text(
                    '$prefix.',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ),
                Expanded(
                  child: _buildInlineRichText(
                    body,
                    normalColor: normalTextColor,
                    fontSize: 14.5,
                    lineHeight: 1.5,
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 4));
      } else {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _buildInlineRichText(
              trimmed,
              normalColor: normalTextColor,
              fontSize: 14.5,
              lineHeight: 1.5,
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildInlineRichText(
    String text, {
    required Color normalColor,
    required double fontSize,
    required double lineHeight,
  }) {
    final baseStyle = TextStyle(
      fontFamily: 'Outfit',
      fontSize: fontSize,
      height: lineHeight,
      color: normalColor,
    );

    final spans = <InlineSpan>[];
    final regex = RegExp(r'(\*\*.*?\*\*|\*.*?\*|`.*?`)');
    var currentIndex = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > currentIndex) {
        spans.add(
          TextSpan(
            text: text.substring(currentIndex, match.start),
            style: baseStyle,
          ),
        );
      }

      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**') && token.length >= 4) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(fontWeight: FontWeight.bold),
          ),
        );
      } else if (token.startsWith('`') &&
          token.endsWith('`') &&
          token.length >= 2) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: fontSize - 1.5,
              color: isDark
                  ? const Color(0xFFE5C07B)
                  : const Color(0xFF7C3AED),
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.black.withValues(alpha: 0.05),
            ),
          ),
        );
      } else if (token.startsWith('*') &&
          token.endsWith('*') &&
          token.length >= 2) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else {
        spans.add(TextSpan(text: token, style: baseStyle));
      }

      currentIndex = match.end;
    }

    if (currentIndex < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(currentIndex),
          style: baseStyle,
        ),
      );
    }

    return Text.rich(TextSpan(children: spans));
  }
}
