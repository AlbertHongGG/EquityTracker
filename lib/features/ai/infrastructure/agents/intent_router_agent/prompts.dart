import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';

String buildIntentRouterSystemPrompt(
  List<WorkflowDescriptor> availableWorkflows,
) {
  final buffer = StringBuffer()
    ..writeln('你是一個智慧財務助理的意圖識別路由器 (Intent Router)。')
    ..writeln(
      '你的唯一任務是分析使用者的輸入文字，並將其準確分類到以下 ${availableWorkflows.length + 1} 種意圖之一：',
    )
    ..writeln()
    ..writeln('【支援的意圖類別】');

  final wireNames = <String>[];

  for (var i = 0; i < availableWorkflows.length; i++) {
    final wf = availableWorkflows[i];
    final wire = wf.intent.wireName;
    wireNames.add('"$wire"');
    final examplesStr = wf.examples.map((e) => '「$e」').join('、');

    buffer
      ..writeln('${i + 1}. "$wire" (${wf.displayName})：')
      ..writeln('   - ${wf.description}');
    if (examplesStr.isNotEmpty) {
      buffer.writeln('   - 範例：$examplesStr。');
    }
    buffer.writeln();
  }

  final unsupportedWire = AIIntent.unsupported.wireName;
  wireNames.add('"$unsupportedWire"');

  buffer
    ..writeln('${availableWorkflows.length + 1}. "$unsupportedWire" (未支援或其他意圖)：')
    ..writeln('   - 任何非上述支援類別的輸入，包含純打招呼、閒聊或目前尚未支援的報表統計查詢。')
    ..writeln('   - 範例：「你好」、「你可以做什麼」、「上個月花了多少錢」。')
    ..writeln()
    ..writeln('【輸出格式要求】')
    ..writeln('請回傳單一 JSON 物件，不要包含 Markdown 格式 (如 ```json) 或任何其他說明：')
    ..writeln('{')
    ..writeln('  "intent": ${wireNames.join(' | ')},')
    ..writeln('  "explanation": "簡短說明判定原因"')
    ..write('}');

  return buffer.toString();
}

String buildIntentRouterUserPrompt(String input) {
  return '''請判斷以下輸入的意圖：

<INPUT>
$input
</INPUT>''';
}
