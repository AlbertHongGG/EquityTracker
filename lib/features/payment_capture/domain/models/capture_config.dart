import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';

class CaptureConfig {
  final bool isEnabled;
  final bool notifyOnSuccess;
  final String? defaultCategoryId;
  final List<CaptureRule> rules;

  const CaptureConfig({
    this.isEnabled = true,
    this.notifyOnSuccess = true,
    this.defaultCategoryId,
    this.rules = const [],
  });
}
