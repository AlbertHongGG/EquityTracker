/// 營業人資訊值物件 (MerchantInfo)
/// 封裝交易選填之營業人名稱、統一編號與地址，統一處理正規化與空值判斷。
class MerchantInfo {
  final String? name;
  final String? taxId;
  final String? address;

  const MerchantInfo({
    this.name,
    this.taxId,
    this.address,
  });

  const MerchantInfo.empty()
      : name = null,
        taxId = null,
        address = null;

  static String? _normalizeField(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// 回傳去除前後空白且將空字串轉為 null 的正規化實例。
  MerchantInfo get normalized => MerchantInfo(
        name: _normalizeField(name),
        taxId: _normalizeField(taxId),
        address: _normalizeField(address),
      );

  bool get isEmpty =>
      _normalizeField(name) == null &&
      _normalizeField(taxId) == null &&
      _normalizeField(address) == null;

  bool get isNotEmpty => !isEmpty;

  int get filledCount {
    int count = 0;
    if (_normalizeField(name) != null) count++;
    if (_normalizeField(taxId) != null) count++;
    if (_normalizeField(address) != null) count++;
    return count;
  }

  MerchantInfo copyWith({
    String? name,
    String? taxId,
    String? address,
  }) {
    return MerchantInfo(
      name: name ?? this.name,
      taxId: taxId ?? this.taxId,
      address: address ?? this.address,
    );
  }

  factory MerchantInfo.fromMap(Map<String, dynamic> map) {
    return MerchantInfo(
      name: _normalizeField(map['merchantName'] as String?),
      taxId: _normalizeField(map['taxId'] as String?),
      address: _normalizeField(map['address'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    final norm = normalized;
    return {
      'merchantName': norm.name,
      'taxId': norm.taxId,
      'address': norm.address,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MerchantInfo &&
        other.name == name &&
        other.taxId == taxId &&
        other.address == address;
  }

  @override
  int get hashCode => Object.hash(name, taxId, address);
}
