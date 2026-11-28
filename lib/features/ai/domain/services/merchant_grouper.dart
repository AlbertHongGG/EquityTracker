import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 相同營業人指紋的交易分組 (Value Object)
///
/// 避免對同一間商店的多筆發票重複查詢地圖與重複呼叫 LLM，
/// 並確保同營業人底下的所有交易取得完全一致的標準店名。
class MerchantResolutionGroup {
  final String groupKey;
  final String sampleTitle;
  final AIMerchantInfo merchantInfo;
  final List<AITransactionSummary> transactions;
  final String? primaryMapQuery;
  final String? fallbackMapQuery;

  const MerchantResolutionGroup({
    required this.groupKey,
    required this.sampleTitle,
    required this.merchantInfo,
    required this.transactions,
    this.primaryMapQuery,
    this.fallbackMapQuery,
  });
}

/// 確定性營業人指紋分組與地圖查詢詞組裝器 (Domain Service)
class MerchantGrouper {
  const MerchantGrouper();

  /// 移除台灣發票常見的公司法人與分公司編號冗詞，提升地圖檢索命中率
  static String cleanLegalName(String raw) {
    return raw
        .trim()
        .replaceAll(
          RegExp(
            r'(股份有限公司|有限公司|第[零一二三四五六七八九十百千\d]+分公司|分公司)',
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  List<MerchantResolutionGroup> group(
    List<AITransactionSummary> transactions,
  ) {
    final buckets = <String, List<AITransactionSummary>>{};
    final metaByKey = <String, ({String title, AIMerchantInfo merchant})>{};

    for (final tx in transactions) {
      final normMerchant = tx.merchantInfo.normalized;
      final normTitle = tx.title.trim();

      // 若標題與營業人資訊皆完全空白，無任何線索可辨識，直接略過
      if (normTitle.isEmpty && normMerchant.isEmpty) {
        continue;
      }

      final key = _buildFingerprint(normTitle, normMerchant);
      buckets.putIfAbsent(key, () => []).add(tx);
      metaByKey.putIfAbsent(
        key,
        () => (title: normTitle, merchant: normMerchant),
      );
    }

    final groups = <MerchantResolutionGroup>[];
    var seq = 1;
    for (final entry in buckets.entries) {
      final meta = metaByKey[entry.key]!;
      final queries = _buildMapQueries(meta.title, meta.merchant);

      groups.add(
        MerchantResolutionGroup(
          groupKey: 'G$seq',
          sampleTitle: meta.title,
          merchantInfo: meta.merchant,
          transactions: List<AITransactionSummary>.unmodifiable(entry.value),
          primaryMapQuery: queries.primary,
          fallbackMapQuery: queries.fallback,
        ),
      );
      seq++;
    }

    return groups;
  }

  String _buildFingerprint(String normTitle, AIMerchantInfo merchant) {
    if (merchant.isNotEmpty) {
      final tax = (merchant.taxId ?? '').toLowerCase();
      final name = (merchant.name ?? '').toLowerCase();
      final addr = (merchant.address ?? '').toLowerCase();
      return 'm:$tax|$name|$addr';
    }
    return 't:${normTitle.toLowerCase()}';
  }

  ({String? primary, String? fallback}) _buildMapQueries(
    String sampleTitle,
    AIMerchantInfo merchant,
  ) {
    final rawName = merchant.name ?? sampleTitle;
    final cleanedName = cleanLegalName(rawName);
    final address = merchant.address;

    String? primary;
    String? fallback;

    if (address != null && cleanedName.isNotEmpty) {
      primary = '$cleanedName $address';
      fallback = address;
    } else if (address != null) {
      primary = address;
      fallback = null;
    } else if (cleanedName.isNotEmpty) {
      primary = cleanedName;
      fallback = null;
    }

    return (primary: primary, fallback: fallback);
  }
}
