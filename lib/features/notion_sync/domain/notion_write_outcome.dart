import 'dart:convert';

/// Notion 單筆遠端寫入操作之語意化結果
enum NotionWriteOutcome {
  /// HTTP 200 正常完成
  succeeded,

  /// 遠端頁面已不存在 (404) 或已封存／進垃圾桶 (400 archived / in_trash)
  remoteGoneOrArchived,

  /// 暫態失敗（網路異常、429、5xx 或其他錯誤），應保留本地狀態待下次重試
  transientFailure,
}

/// 決定論分類 Notion PATCH 回應語意（零 I/O 純函式）
NotionWriteOutcome classifyNotionWriteResponse(
  int statusCode,
  String responseBody,
) {
  if (statusCode == 200) {
    return NotionWriteOutcome.succeeded;
  }
  if (statusCode == 404) {
    return NotionWriteOutcome.remoteGoneOrArchived;
  }
  if (statusCode == 400) {
    final normalized = responseBody.toLowerCase();
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final message = (decoded['message'] as String?)?.toLowerCase() ?? '';
        if (message.contains('archived') || message.contains('in_trash')) {
          return NotionWriteOutcome.remoteGoneOrArchived;
        }
      }
    } catch (_) {
      // 非 JSON 格式時退回純文字特徵檢查
    }
    if (normalized.contains('archived') || normalized.contains('in_trash')) {
      return NotionWriteOutcome.remoteGoneOrArchived;
    }
  }
  return NotionWriteOutcome.transientFailure;
}
