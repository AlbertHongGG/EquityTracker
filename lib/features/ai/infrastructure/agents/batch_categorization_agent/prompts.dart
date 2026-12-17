import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

String buildBatchCategorizationSystemPrompt(
  List<({String code, String name})> codedCategories,
  String fallbackCode,
) {
  final categoryListText =
      codedCategories.map((c) => '${c.code}: ${c.name}').join('\n');

  return '''你是財務交易批次分類助手。請依據每筆交易的 title（店家）與 note（品項備註），從下方清單挑選最適合的分類短代碼。

【分類代碼表】
$categoryListText

【規則】
1. 只能輸出上方清單存在的短代碼（例如 c1），嚴禁自創。
2. 若資訊過少無法判斷，填入預設代碼：$fallbackCode。
3. 嚴格保留每筆原始 id。

【輸出格式】
僅輸出單一緊湊 JSON 陣列，不要包含 Markdown 標記、理由或任何說明：
[{"id":12,"c":"$fallbackCode"}]''';
}

String buildBatchCategorizationUserPrompt(List<AITransactionSummary> items) {
  final itemsJson = items
      .map(
        (t) => {
          'id': t.id,
          'title': t.title,
          if (t.note != null && t.note!.trim().isNotEmpty) 'note': t.note!.trim(),
        },
      )
      .toList();

  return jsonEncode(itemsJson);
}
