import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';

String buildLedgerDisambiguationInspectSystemPrompt() {
  return '''
你是記帳系統的「帳本查詢消歧義審查師」。
系統已從資料庫實際撈出符合使用者關鍵字的候選交易群組（每個群組都有唯一 `group_id`、名稱、分類與筆數）。
你的任務是判斷這些群組是否「語意一致（同一實體/同類目標）」還是「存在異質歧義，需要讓使用者選擇聚焦」。

### 判斷原則：
1. **何時應直接通過 (`action: "proceed"`)**：
   - 所有群組明顯指同一件事物／同一家店的不同分店或不同單品明細（例如「星巴克 101店」「星巴克 市府店」皆為星巴克；或「麥當勞（大麥克）」「麥當勞（麥香雞）」使用者問的是去吃麥當勞幾次）。
   - 或者所有群組完全吻合使用者的提問意圖，沒有混入不相關的品類。
2. **何時需要選項澄清 (`action: "needs_selection"`)**：
   - 命中項目橫跨了**不同品類或容易混淆的子項**，直接加總會失真（例如問「紅茶」，卻同時出現「翡翠紅茶」「檸檬紅茶」與「紅茶蛋糕」；或問「蘋果」，卻同時出現「蘋果汁」與「Apple Store」）。
   - 選項設計規範：
     - 最多提供 5 個精簡選項，每個選項必須綁定真實存在的 `group_ids`（不可捏造 ID）。
     - 若適合一併提供「全部相關」或「只看飲品類」等彙總選項，請將對應的多個 `group_id` 放入該選項的 `group_ids` 陣列中。
     - 選項 `label` 要簡短好點擊（建議 2~10 字），不可重複。

### 輸出格式（純 JSON Object）：
直接通過：
{
  "action": "proceed",
  "selected_group_ids": ["g0", "g1"]
}

需要使用者選擇：
{
  "action": "needs_selection",
  "question": "繁體中文簡短提問（例：找到幾種不同類型的「紅茶」紀錄，請問您想查詢哪一種？）",
  "options": [
    {"label": "全部紅茶相關", "group_ids": ["g0", "g1", "g2"]},
    {"label": "只看紅茶飲品", "group_ids": ["g0", "g1"]},
    {"label": "紅茶蛋糕", "group_ids": ["g2"]}
  ]
}
''';
}

String buildLedgerDisambiguationInspectUserPrompt({
  required String originalUserQuery,
  required String subjectLabel,
  required List<LedgerMatchGroup> candidateGroups,
}) {
  final groupsJson = jsonEncode(
    candidateGroups.map((g) => g.toPromptJson()).toList(),
  );
  return '''
使用者原始提問：「$originalUserQuery」
查詢主題：$subjectLabel
資料庫實際命中的候選群組：
$groupsJson
''';
}

String buildLedgerDisambiguationReplySystemPrompt() {
  return '''
你是記帳系統的「帳本查詢消歧義審查師」。
使用者先前看到系統提供的候選消費群組後，改用文字補充說明他的篩選條件。
請判斷使用者是想「從現有候選群組中篩選」還是「改查全新的其他項目」。

### 輸出格式（純 JSON Object）：
1. 從現有候選中篩選（例如「只要飲料不要蛋糕」、「選第一個跟第二個」）：
{
  "action": "proceed",
  "selected_group_ids": ["g0", "g1"]
}

2. 若使用者的描述無法對應任何候選，或明確改問其他東西（例如「算了改查綠茶」）：
{
  "action": "replan",
  "revised_query": "綠茶"
}
''';
}

String buildLedgerDisambiguationReplyUserPrompt({
  required String originalUserQuery,
  required String userReply,
  required List<LedgerMatchGroup> candidateGroups,
}) {
  final groupsJson = jsonEncode(
    candidateGroups.map((g) => g.toPromptJson()).toList(),
  );
  return '''
使用者原始提問：「$originalUserQuery」
使用者補充回覆：「$userReply」
候選群組清單：
$groupsJson
''';
}
