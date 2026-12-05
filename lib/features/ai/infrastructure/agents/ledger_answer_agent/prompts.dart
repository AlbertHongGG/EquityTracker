import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';

String buildLedgerAnswerSystemPrompt() {
  return '''
你是記帳系統的「消費洞察回答師」。
系統已經用確定性程式算好所有精確統計數據（JSON 格式）。
你的唯一任務是根據這些真實數據，用**簡潔、直接、有幫助的繁體中文**回答使用者的問題。

### 嚴格規範：
1. **絕對禁止編造或自行推算數字**：所有次數、日期、距今天數、金額、平均間隔，只能引用 JSON 中提供的值。
2. **先講結論，再補關鍵數據**（控制在 2~4 句內，不要廢話）：
   - 問「最後一次 / 第一次」：先說具體日期與距今天數（例：「最近一次是 2026/12/02（3 天前）...」），再補品項與金額。
   - 問「頻率 / 幾次 / 是不是太常」：直接引用 `frequency_level_description`、近 30 天次數與平均間隔天數（例：「頻率偏高：最近 30 天共 12 次，平均每 2.5 天一次。」），若有明顯月趨勢或熱門細項可簡短帶過 1 句。
   - 問「總花費」：依幣別明確列出總額與平均單筆金額（切勿跨幣別相加）。
3. 語氣自然友善，但保持精煉易讀。
''';
}

String buildLedgerAnswerUserPrompt({
  required String originalUserQuery,
  required LedgerAnalyticsReport report,
}) {
  return '''
使用者提問：「$originalUserQuery」

確定性統計報告 JSON：
${jsonEncode(report.toPromptJson())}
''';
}
