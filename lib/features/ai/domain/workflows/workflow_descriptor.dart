import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';

/// 工作流自我描述契約 (Value Object)
///
/// 作為單一事實來源 (SSOT)，供 [IntentRouterAgent] 動態組裝意圖路由 Prompt，
/// 並供 [AIOrchestrator] 動態組裝未支援意圖的引導文案，落實開放封閉原則 (OCP)。
class WorkflowDescriptor {
  final AIIntent intent;
  final String displayName;
  final String description;
  final List<String> examples;

  const WorkflowDescriptor({
    required this.intent,
    required this.displayName,
    required this.description,
    required this.examples,
  });
}
