/// 依品項／店家分群後的真實帳本候選群組
///
/// 每個群組綁定確定性的 [groupId] 與 [transactionIds]，
/// 供查後消歧義審查與零延遲快照過濾使用。
class LedgerMatchGroup {
  final String groupId;
  final String displayLabel;
  final List<String> categoryNames;
  final int count;
  final DateTime latestDate;
  final List<int> transactionIds;

  const LedgerMatchGroup({
    required this.groupId,
    required this.displayLabel,
    required this.categoryNames,
    required this.count,
    required this.latestDate,
    required this.transactionIds,
  });

  Map<String, dynamic> toPromptJson() => {
        'group_id': groupId,
        'label': displayLabel,
        'categories': categoryNames,
        'count': count,
        'latest_date': latestDate.toIso8601String().substring(0, 10),
      };
}

/// 查後消歧義選項（預先綁定真實群組 IDs，點擊即可零 LLM 過濾）
class LedgerDisambiguationOption {
  final String label;
  final List<String> groupIds;

  const LedgerDisambiguationOption({
    required this.label,
    required this.groupIds,
  });
}
