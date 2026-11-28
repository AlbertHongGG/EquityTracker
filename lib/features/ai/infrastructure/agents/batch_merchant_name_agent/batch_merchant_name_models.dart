import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';

/// 單一營業人群組的店名辨識候選輸入
class MerchantResolutionCandidate {
  final String groupKey;
  final String originalTitle;
  final AIMerchantInfo merchantInfo;
  final List<StoreSearchResult> mapCandidates;

  const MerchantResolutionCandidate({
    required this.groupKey,
    required this.originalTitle,
    required this.merchantInfo,
    required this.mapCandidates,
  });
}

/// 批次營業人店名判別輸入契約
class BatchMerchantNameInput {
  final List<MerchantResolutionCandidate> candidates;

  const BatchMerchantNameInput({
    required this.candidates,
  });
}

enum MerchantConfidence {
  high,
  medium,
  low;

  static MerchantConfidence fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'high':
        return MerchantConfidence.high;
      case 'medium':
        return MerchantConfidence.medium;
      default:
        return MerchantConfidence.low;
    }
  }
}

/// AI 對單一營業人群組的真實店名判別提案
class MerchantNameProposal {
  final String groupKey;
  final String? resolvedName;
  final MerchantConfidence confidence;
  final String reason;

  const MerchantNameProposal({
    required this.groupKey,
    required this.resolvedName,
    required this.confidence,
    required this.reason,
  });

  factory MerchantNameProposal.fromMap(Map<String, dynamic> map) {
    final rawName = (map['resolvedName'] as String?)?.trim();
    return MerchantNameProposal(
      groupKey: (map['groupKey'] as String?)?.trim() ?? '',
      resolvedName: (rawName == null || rawName.isEmpty) ? null : rawName,
      confidence: MerchantConfidence.fromString(map['confidence'] as String?),
      reason: (map['reason'] as String?)?.trim() ?? '',
    );
  }
}
