import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

String buildBatchCategorizationSystemPrompt(
  List<({String code, String name})> codedCategories,
  String fallbackCode,
) {
  final categoryListText =
      codedCategories.map((c) => '${c.code}: ${c.name}').join('\n');

  return '''你是財務交易批次分類助手。請依據每筆交易的 title（店家）與 note（品項備註），先用 2~6 字精簡歸納品項本質（r），再從下方清單挑選最適合的分類短代碼（c）。

【分類代碼表】
$categoryListText

【規則】
1. 每個物件的 r 必須排在 c 前面，以 2~6 字簡述判斷依據（例如「可可飲料」「洗衣精日用」「ibon列印」），嚴禁超過 6 字。
2. c 只能輸出上方清單存在的短代碼（例如 c1），嚴禁自創。
3. 若資訊過少無法判斷，c 填入預設代碼：$fallbackCode。
4. 嚴格保留每筆原始 id。

【輸出格式】
僅輸出單一緊湊 JSON 陣列，不要包含 Markdown 標記或任何額外說明：
[{"id":12,"r":"品項歸納","c":"$fallbackCode"}]''';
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
