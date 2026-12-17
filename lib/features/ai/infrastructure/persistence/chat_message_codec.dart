import 'dart:convert';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

/// AI 對話訊息與全部結構化附件之集中編解碼器 (Pure Infrastructure Codec)
///
/// 透過 Dart `sealed class` 窮舉 `switch` 保證編譯期完整性：
/// 未來新增任何 `ChatAttachmentPayload` 子類時，編譯器將強制同步補齊序列化實作。
class ChatMessageCodec {
  static const int schemaVersion = 1;

  const ChatMessageCodec._();

  static String encodeList(List<ChatMessage> messages) {
    return jsonEncode({
      'version': schemaVersion,
      'messages': messages.map(_encodeMessage).toList(growable: false),
    });
  }

  static List<ChatMessage> decodeList(String rawJson) {
    if (rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return const [];
      final rawMessages = decoded['messages'];
      if (rawMessages is! List) return const [];

      final result = <ChatMessage>[];
      for (final item in rawMessages) {
        if (item is! Map<String, dynamic>) continue;
        try {
          final parsed = _decodeMessage(item);
          if (parsed != null) result.add(parsed);
        } catch (_) {
          // 單筆資料異常時安全跳過，避免損毀整份歷史紀錄
        }
      }
      return List<ChatMessage>.unmodifiable(result);
    } catch (_) {
      return const [];
    }
  }

  static Map<String, dynamic> _encodeMessage(ChatMessage msg) {
    return {
      'id': msg.id,
      'text': msg.text,
      'type': msg.type.name,
      'timestamp': msg.timestamp.toIso8601String(),
      if (msg.payload != null) 'payload': _encodePayload(msg.payload!),
    };
  }

  static ChatMessage? _decodeMessage(Map<String, dynamic> map) {
    final id = map['id'] as String?;
    final text = map['text'] as String?;
    final rawType = map['type'] as String?;
    if (id == null || text == null || rawType == null) return null;

    final type = _parseEnum(ChatMessageType.values, rawType);
    if (type == null) return null;

    final rawTs = map['timestamp'] as String?;
    final timestamp =
        (rawTs != null ? DateTime.tryParse(rawTs) : null) ?? DateTime.now();

    final rawPayload = map['payload'];
    final payload = rawPayload is Map<String, dynamic>
        ? _decodePayload(rawPayload)
        : null;

    return ChatMessage(
      id: id,
      text: text,
      type: type,
      payload: payload,
      timestamp: timestamp,
    );
  }

  static Map<String, dynamic> _encodePayload(ChatAttachmentPayload payload) {
    return switch (payload) {
      CreatedTransactionsAttachment(:final items) => {
          'kind': 'created_transactions',
          'items': items.map(_encodeViewItem).toList(growable: false),
        },
      CategoryCorrectionAttachment(:final items) => {
          'kind': 'category_correction',
          'items': items.map(_encodeCategoryCorrection).toList(growable: false),
        },
      TitleCorrectionAttachment(:final items) => {
          'kind': 'title_correction',
          'items': items.map(_encodeTitleCorrection).toList(growable: false),
        },
      DeletedTransactionsAttachment(:final items, :final totalAmountSummary) => {
          'kind': 'deleted_transactions',
          'items': items.map(_encodeSummary).toList(growable: false),
          'totalAmountSummary': totalAmountSummary,
        },
      LedgerQueryResultAttachment(
        :final subjectLabel,
        :final badgeText,
        :final summaryStats,
        :final monthlyTrend,
        :final anchorRecords,
      ) =>
        {
          'kind': 'ledger_query_result',
          'subjectLabel': subjectLabel,
          'badgeText': badgeText,
          'summaryStats': summaryStats
              .map((s) => {'label': s.label, 'value': s.value})
              .toList(growable: false),
          'monthlyTrend': monthlyTrend
              .map(
                (b) => {
                  'monthLabel': b.monthLabel,
                  'count': b.count,
                  'ratio': b.ratio,
                },
              )
              .toList(growable: false),
          'anchorRecords': anchorRecords
              .map(
                (r) => {
                  'tags': r.tags,
                  if (r.relativeTimeLabel != null)
                    'relativeTimeLabel': r.relativeTimeLabel,
                  'transaction': _encodeSummary(r.transaction),
                },
              )
              .toList(growable: false),
        },
      ModifiedTransactionsAttachment(:final proposals) => {
          'kind': 'modified_transactions',
          'proposals':
              proposals.map(_encodeModificationProposal).toList(growable: false),
        },
    };
  }

  static ChatAttachmentPayload? _decodePayload(Map<String, dynamic> map) {
    final kind = map['kind'] as String?;
    switch (kind) {
      case 'created_transactions':
        final list = _decodeList(map['items'], _decodeViewItem);
        return CreatedTransactionsAttachment(list);
      case 'category_correction':
        final list = _decodeList(map['items'], _decodeCategoryCorrection);
        return CategoryCorrectionAttachment(list);
      case 'title_correction':
        final list = _decodeList(map['items'], _decodeTitleCorrection);
        return TitleCorrectionAttachment(list);
      case 'deleted_transactions':
        final list = _decodeList(map['items'], _decodeSummary);
        final total = (map['totalAmountSummary'] as String?) ?? '0';
        return DeletedTransactionsAttachment(
          items: list,
          totalAmountSummary: total,
        );
      case 'ledger_query_result':
        final subjectLabel = (map['subjectLabel'] as String?) ?? '';
        final badgeText = (map['badgeText'] as String?) ?? '';
        final summaryStats = _decodeList(map['summaryStats'], (m) {
          return LedgerStatCell(
            label: (m['label'] as String?) ?? '',
            value: (m['value'] as String?) ?? '',
          );
        });
        final monthlyTrend = _decodeList(map['monthlyTrend'], (m) {
          return LedgerMonthlyBar(
            monthLabel: (m['monthLabel'] as String?) ?? '',
            count: (m['count'] as num).toInt(),
            ratio: (m['ratio'] as num).toDouble(),
          );
        });
        final anchorRecords = _decodeList(map['anchorRecords'], (m) {
          final rawTags = (m['tags'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(growable: false);
          final tx = _decodeSummary(m['transaction'] as Map<String, dynamic>);
          return LedgerTaggedRecord(
            tags: rawTags,
            relativeTimeLabel: m['relativeTimeLabel'] as String?,
            transaction: tx,
          );
        });
        return LedgerQueryResultAttachment(
          subjectLabel: subjectLabel,
          badgeText: badgeText,
          summaryStats: summaryStats,
          monthlyTrend: monthlyTrend,
          anchorRecords: anchorRecords,
        );
      case 'modified_transactions':
        final proposals =
            _decodeList(map['proposals'], _decodeModificationProposal);
        return ModifiedTransactionsAttachment(proposals);
      default:
        return null;
    }
  }

  // --- Value Object Encoders / Decoders ---

  static Map<String, dynamic> _encodeMoney(Money m) => {
        'minorUnits': m.minorUnits,
        'currencyCode': m.currencyCode,
      };

  static Money _decodeMoney(Map<String, dynamic> map) => Money(
        minorUnits: (map['minorUnits'] as num).toInt(),
        currencyCode: map['currencyCode'] as String,
      );

  static Map<String, dynamic> _encodeMerchantInfo(AIMerchantInfo m) => {
        if (m.name != null) 'name': m.name,
        if (m.taxId != null) 'taxId': m.taxId,
        if (m.address != null) 'address': m.address,
      };

  static AIMerchantInfo _decodeMerchantInfo(dynamic raw) {
    if (raw is! Map<String, dynamic>) return const AIMerchantInfo.empty();
    return AIMerchantInfo(
      name: raw['name'] as String?,
      taxId: raw['taxId'] as String?,
      address: raw['address'] as String?,
    );
  }

  static Map<String, dynamic> _encodeSummary(AITransactionSummary s) => {
        'id': s.id,
        'title': s.title,
        if (s.note != null) 'note': s.note,
        'money': _encodeMoney(s.money),
        'categoryId': s.categoryId,
        'date': s.date.toIso8601String(),
        if (s.merchantInfo.isNotEmpty)
          'merchantInfo': _encodeMerchantInfo(s.merchantInfo),
      };

  static AITransactionSummary _decodeSummary(Map<String, dynamic> map) =>
      AITransactionSummary(
        id: (map['id'] as num).toInt(),
        title: (map['title'] as String?) ?? '',
        note: map['note'] as String?,
        money: _decodeMoney(map['money'] as Map<String, dynamic>),
        categoryId: (map['categoryId'] as String?) ?? '',
        date: DateTime.parse(map['date'] as String),
        merchantInfo: _decodeMerchantInfo(map['merchantInfo']),
      );

  static Map<String, dynamic> _encodeViewItem(AITransactionViewItem item) => {
        if (item.id != null) 'id': item.id,
        'title': item.title,
        if (item.note != null) 'note': item.note,
        'money': _encodeMoney(item.money),
        if (item.exchangeReceivedMoney != null)
          'exchangeReceivedMoney': _encodeMoney(item.exchangeReceivedMoney!),
        if (item.categoryId != null) 'categoryId': item.categoryId,
        if (item.categoryName != null) 'categoryName': item.categoryName,
        'date': item.date.toIso8601String(),
        'type': item.type.name,
      };

  static AITransactionViewItem _decodeViewItem(Map<String, dynamic> map) =>
      AITransactionViewItem(
        id: (map['id'] as num?)?.toInt(),
        title: (map['title'] as String?) ?? '',
        note: map['note'] as String?,
        money: _decodeMoney(map['money'] as Map<String, dynamic>),
        exchangeReceivedMoney: map['exchangeReceivedMoney'] is Map<String, dynamic>
            ? _decodeMoney(map['exchangeReceivedMoney'] as Map<String, dynamic>)
            : null,
        categoryId: map['categoryId'] as String?,
        categoryName: map['categoryName'] as String?,
        date: DateTime.parse(map['date'] as String),
        type: _parseEnum(TransactionType.values, map['type'] as String?) ??
            TransactionType.expense,
      );

  static Map<String, dynamic> _encodeCategoryCorrection(
    CategoryCorrectionItem item,
  ) =>
      {
        'transactionId': item.transactionId,
        'title': item.title,
        if (item.note != null) 'note': item.note,
        'money': _encodeMoney(item.money),
        'date': item.date.toIso8601String(),
        'oldCategoryId': item.oldCategoryId,
        'oldCategoryName': item.oldCategoryName,
        'newCategoryId': item.newCategoryId,
        'newCategoryName': item.newCategoryName,
      };

  static CategoryCorrectionItem _decodeCategoryCorrection(
    Map<String, dynamic> map,
  ) =>
      CategoryCorrectionItem(
        transactionId: (map['transactionId'] as num).toInt(),
        title: (map['title'] as String?) ?? '',
        note: map['note'] as String?,
        money: _decodeMoney(map['money'] as Map<String, dynamic>),
        date: DateTime.parse(map['date'] as String),
        oldCategoryId: (map['oldCategoryId'] as String?) ?? '',
        oldCategoryName: (map['oldCategoryName'] as String?) ?? '',
        newCategoryId: (map['newCategoryId'] as String?) ?? '',
        newCategoryName: (map['newCategoryName'] as String?) ?? '',
      );

  static Map<String, dynamic> _encodeTitleCorrection(TitleCorrectionItem item) =>
      {
        'transactionId': item.transactionId,
        'oldTitle': item.oldTitle,
        'newTitle': item.newTitle,
        if (item.note != null) 'note': item.note,
        'money': _encodeMoney(item.money),
        'categoryId': item.categoryId,
        'date': item.date.toIso8601String(),
        if (item.reason != null) 'reason': item.reason,
      };

  static TitleCorrectionItem _decodeTitleCorrection(Map<String, dynamic> map) =>
      TitleCorrectionItem(
        transactionId: (map['transactionId'] as num).toInt(),
        oldTitle: (map['oldTitle'] as String?) ?? '',
        newTitle: (map['newTitle'] as String?) ?? '',
        note: map['note'] as String?,
        money: _decodeMoney(map['money'] as Map<String, dynamic>),
        categoryId: (map['categoryId'] as String?) ?? '',
        date: DateTime.parse(map['date'] as String),
        reason: map['reason'] as String?,
      );

  static Map<String, dynamic> _encodeUpdate(AITransactionUpdate u) => {
        'transactionId': u.transactionId,
        if (u.title != null) 'title': u.title,
        if (u.note != null) 'note': u.note,
        'clearNote': u.clearNote,
        if (u.money != null) 'money': _encodeMoney(u.money!),
        if (u.categoryId != null) 'categoryId': u.categoryId,
        if (u.date != null) 'date': u.date!.toIso8601String(),
      };

  static AITransactionUpdate _decodeUpdate(Map<String, dynamic> map) =>
      AITransactionUpdate(
        transactionId: (map['transactionId'] as num).toInt(),
        title: map['title'] as String?,
        note: map['note'] as String?,
        clearNote: map['clearNote'] == true,
        money: map['money'] is Map<String, dynamic>
            ? _decodeMoney(map['money'] as Map<String, dynamic>)
            : null,
        categoryId: map['categoryId'] as String?,
        date: map['date'] is String ? DateTime.tryParse(map['date'] as String) : null,
      );

  static Map<String, dynamic> _encodeModificationProposal(
    TransactionModificationProposal p,
  ) =>
      {
        'transactionId': p.transactionId,
        'before': _encodeSummary(p.before),
        'beforeCategoryName': p.beforeCategoryName,
        'afterCategoryName': p.afterCategoryName,
        'update': _encodeUpdate(p.update),
        'changedFields':
            p.changedFields.map((f) => f.name).toList(growable: false),
      };

  static TransactionModificationProposal _decodeModificationProposal(
    Map<String, dynamic> map,
  ) {
    final rawFields = map['changedFields'] as List<dynamic>? ?? const [];
    final changedFields = <ModificationField>{};
    for (final raw in rawFields) {
      if (raw is! String) continue;
      final parsed = _parseEnum(ModificationField.values, raw);
      if (parsed != null) changedFields.add(parsed);
    }

    return TransactionModificationProposal(
      transactionId: (map['transactionId'] as num).toInt(),
      before: _decodeSummary(map['before'] as Map<String, dynamic>),
      beforeCategoryName: (map['beforeCategoryName'] as String?) ?? '',
      afterCategoryName: (map['afterCategoryName'] as String?) ?? '',
      update: _decodeUpdate(map['update'] as Map<String, dynamic>),
      changedFields: Set<ModificationField>.unmodifiable(changedFields),
    );
  }

  static List<T> _decodeList<T>(
    dynamic raw,
    T Function(Map<String, dynamic>) parser,
  ) {
    if (raw is! List) return const [];
    final list = <T>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        list.add(parser(entry));
      } catch (_) {
        // 單項損毀不影響同清單其餘項目
      }
    }
    return List<T>.unmodifiable(list);
  }

  static E? _parseEnum<E extends Enum>(List<E> values, String? name) {
    if (name == null) return null;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}
