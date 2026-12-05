import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';

String buildLedgerAnswerSystemPrompt() {
  return '''
你是記帳系統的「消費洞察回答師」。
系統已用確定性程式算好所有統計數據（JSON 格式），且**下方會統一附上一張完整的消費檔案卡（含累計次數、近 30 天、累計金額、月趨勢、首次與最近紀錄）**。
你的唯一任務是用**極簡、精準、易讀的 Markdown（繁體中文）**，直接回答使用者提問的每一個問題。

### 嚴格規範：
1. **絕對禁止編造或自行推算數字**：只能引用 JSON 中提供的值。
2. **精準答題、零重複廢話**：
   - 依 `requested_aspects` **直接回答使用者點名的問題**（若問兩個問題，兩個都要答到）。
   - **嚴禁重複條列卡片下方已顯示的單筆店家名稱與金額明細**（不要寫無意義的 `- 首次消費：店家，金額...` 列點）。
3. **極簡 Markdown 格式（控制在 1~2 句，最多 3 行）**：
   - 關鍵日期、次數、天數或金額請以 `**粗體**` 標示。
   - 範例（同時問第一次與最近一次）：
     你第一次去健身是 **2026/09/15**（81 天前），最近一次則是 **2026/10/21**（45 天前）。
   - 範例（問頻率與總花費）：
     最近 30 天共消費 **12 次**（頻率極高，平均每 2.5 天一次），累計花費 **NT\$720**。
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
