import 'package:equity_tracker/features/payment_capture/domain/models/match_policy.dart';

class CaptureRule {
  final String id;
  final String name;
  final MatchPolicy matchPolicy;
  final List<String> packageNames;
  final List<String> titleKeywords;
  final List<String> bodyKeywords;
  final List<String> excludeKeywords;
  final String transactionTitle;
  final String? categoryId;
  final String? currencyCode;
  final bool isEnabled;
  final bool isPreset;

  const CaptureRule({
    required this.id,
    required this.name,
    this.matchPolicy = MatchPolicy.packageOrTitle,
    required this.packageNames,
    required this.titleKeywords,
    this.bodyKeywords = const [],
    this.excludeKeywords = const [],
    required this.transactionTitle,
    this.categoryId,
    this.currencyCode,
    this.isEnabled = true,
    this.isPreset = true,
  });

  CaptureRule copyWith({
    String? id,
    String? name,
    MatchPolicy? matchPolicy,
    List<String>? packageNames,
    List<String>? titleKeywords,
    List<String>? bodyKeywords,
    List<String>? excludeKeywords,
    String? transactionTitle,
    String? categoryId,
    bool clearCategoryId = false,
    String? currencyCode,
    bool clearCurrencyCode = false,
    bool? isEnabled,
    bool? isPreset,
  }) {
    return CaptureRule(
      id: id ?? this.id,
      name: name ?? this.name,
      matchPolicy: matchPolicy ?? this.matchPolicy,
      packageNames: packageNames ?? this.packageNames,
      titleKeywords: titleKeywords ?? this.titleKeywords,
      bodyKeywords: bodyKeywords ?? this.bodyKeywords,
      excludeKeywords: excludeKeywords ?? this.excludeKeywords,
      transactionTitle: transactionTitle ?? this.transactionTitle,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      currencyCode: clearCurrencyCode ? null : (currencyCode ?? this.currencyCode),
      isEnabled: isEnabled ?? this.isEnabled,
      isPreset: isPreset ?? this.isPreset,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'matchPolicy': matchPolicy.wireValue,
      'packageNames': packageNames,
      'titleKeywords': titleKeywords,
      'bodyKeywords': bodyKeywords,
      'excludeKeywords': excludeKeywords,
      'transactionTitle': transactionTitle,
      'categoryId': categoryId,
      'currencyCode': currencyCode,
      'isEnabled': isEnabled,
      'isPreset': isPreset,
    };
  }

  factory CaptureRule.fromJson(Map<String, dynamic> json) {
    return CaptureRule(
      id: json['id'] as String,
      name: json['name'] as String,
      matchPolicy: MatchPolicy.fromWireValue(json['matchPolicy'] as String?),
      packageNames: List<String>.from(json['packageNames'] ?? const []),
      titleKeywords: List<String>.from(json['titleKeywords'] ?? const []),
      bodyKeywords: List<String>.from(json['bodyKeywords'] ?? const []),
      excludeKeywords: List<String>.from(json['excludeKeywords'] ?? const []),
      transactionTitle: json['transactionTitle'] as String,
      categoryId: json['categoryId'] as String?,
      currencyCode: json['currencyCode'] as String?,
      isEnabled: json['isEnabled'] as bool? ?? true,
      isPreset: json['isPreset'] as bool? ?? false,
    );
  }
}
