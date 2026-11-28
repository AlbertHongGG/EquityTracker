/// AI 領域營業人資訊值物件 (Value Object)
///
/// 隔離外部 Transaction 資料層的 `MerchantInfo`，維持 AI 模組防腐層邊界。
class AIMerchantInfo {
  final String? name;
  final String? taxId;
  final String? address;

  const AIMerchantInfo({
    this.name,
    this.taxId,
    this.address,
  });

  const AIMerchantInfo.empty()
      : name = null,
        taxId = null,
        address = null;

  static String? _norm(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  AIMerchantInfo get normalized => AIMerchantInfo(
        name: _norm(name),
        taxId: _norm(taxId),
        address: _norm(address),
      );

  bool get isEmpty =>
      _norm(name) == null && _norm(taxId) == null && _norm(address) == null;

  bool get isNotEmpty => !isEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AIMerchantInfo &&
          name == other.name &&
          taxId == other.taxId &&
          address == other.address;

  @override
  int get hashCode => Object.hash(name, taxId, address);

  @override
  String toString() =>
      'AIMerchantInfo(name: $name, taxId: $taxId, address: $address)';
}
