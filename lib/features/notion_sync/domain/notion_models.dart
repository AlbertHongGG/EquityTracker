import 'dart:convert';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// Notion 單筆遠端寫入操作之語意化結果
enum NotionWriteOutcome {
  /// HTTP 200 正常完成
  succeeded,

  /// 遠端頁面已不存在 (404) 或已封存／進垃圾桶 (400 archived / in_trash)
  remoteGoneOrArchived,

  /// 暫態失敗（網路異常、429、5xx 或其他錯誤），應保留本地狀態待下次重試
  transientFailure,
}

/// 決定論分類 Notion PATCH 回應語意（零 I/O 純函式）
NotionWriteOutcome classifyNotionWriteResponse(
  int statusCode,
  String responseBody,
) {
  if (statusCode == 200) {
    return NotionWriteOutcome.succeeded;
  }
  if (statusCode == 404) {
    return NotionWriteOutcome.remoteGoneOrArchived;
  }
  if (statusCode == 400) {
    final normalized = responseBody.toLowerCase();
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final message = (decoded['message'] as String?)?.toLowerCase() ?? '';
        if (message.contains('archived') || message.contains('in_trash')) {
          return NotionWriteOutcome.remoteGoneOrArchived;
        }
      }
    } catch (_) {
      // 非 JSON 格式時退回純文字特徵檢查
    }
    if (normalized.contains('archived') || normalized.contains('in_trash')) {
      return NotionWriteOutcome.remoteGoneOrArchived;
    }
  }
  return NotionWriteOutcome.transientFailure;
}

class NotionPageDto {
  final String id;
  final DateTime? lastEditedTime;
  final Map<String, dynamic> properties;

  NotionPageDto({
    required this.id,
    this.lastEditedTime,
    required this.properties,
  });

  factory NotionPageDto.fromJson(Map<String, dynamic> json) {
    final rawEdited = json['last_edited_time'] as String?;
    return NotionPageDto(
      id: json['id'] as String,
      lastEditedTime: rawEdited != null ? DateTime.tryParse(rawEdited) : null,
      properties: json['properties'] as Map<String, dynamic>? ?? {},
    );
  }
}

/// 遠端 Notion 交易紀錄快照，附帶最後編輯時間與 Schema 欄位缺漏標記。
class NotionRemoteRecord {
  final TransactionModel transaction;
  final DateTime? lastEditedTime;
  final bool hasSchemaGaps;

  const NotionRemoteRecord({
    required this.transaction,
    this.lastEditedTime,
    this.hasSchemaGaps = false,
  });
}

class NotionTransactionMapper {
  /// 將 [TransactionModel] 序列化為 Notion Page `properties` 負載。
  static Map<String, dynamic> toNotionProperties(
    TransactionModel transaction,
    String? categoryName,
  ) {
    final trimmedNote = transaction.note?.trim() ?? '';
    final properties = <String, dynamic>{
      NotionSchema.title: {
        'title': [
          {
            'text': {'content': transaction.title ?? 'Transaction'},
          },
        ],
      },
      NotionSchema.type: {
        'select': {'name': transaction.type.name},
      },
      NotionSchema.currency: {
        'select': {'name': transaction.money.currencyCode},
      },
      NotionSchema.amount: {'number': transaction.money.majorUnits},
      NotionSchema.date: {
        'date': {'start': NotionDateCodec.formatLocalDateTime(transaction.date)},
      },
      NotionSchema.note: {
        'rich_text': trimmedNote.isEmpty
            ? <Map<String, dynamic>>[]
            : [
                {
                  'text': {'content': trimmedNote},
                },
              ],
      },
    };

    if (transaction.isExchange) {
      final received = transaction.exchangeDetail!.received;
      properties[NotionSchema.counterCurrency] = {
        'select': {'name': received.currencyCode},
      };
      properties[NotionSchema.counterAmount] = {'number': received.majorUnits};
      properties[NotionSchema.category] = {
        'select': {'name': NotionSchema.exchangeCategoryName},
      };
    } else if (categoryName != null && categoryName.isNotEmpty) {
      properties[NotionSchema.category] = {
        'select': {'name': categoryName},
      };
      properties[NotionSchema.counterCurrency] = {'select': null};
      properties[NotionSchema.counterAmount] = {'number': null};
    }

    return properties;
  }

  /// 將遠端 [NotionPageDto] 解析為 [NotionRemoteRecord]（含缺欄偵測）。
  static NotionRemoteRecord toRemoteRecord(
    NotionPageDto dto,
    List<CategoryModel> availableCategories,
  ) {
    final props = dto.properties;
    var hasSchemaGaps = false;

    // 1. Title
    var title = 'Notion Import';
    final nameProp = props[NotionSchema.title]?['title'];
    if (nameProp != null && (nameProp as List).isNotEmpty) {
      title = nameProp[0]['plain_text'] as String? ?? 'Notion Import';
    }

    // 2. Date
    final dateProp = props[NotionSchema.date]?['date']?['start'];
    if (dateProp == null) {
      throw const FormatException('Missing date field (${NotionSchema.date})');
    }
    final date = NotionDateCodec.parseNotionDateToLocal(dateProp.toString());

    // 3. Currency & Amount
    final rawCurrency =
        props[NotionSchema.currency]?['select']?['name']?.toString();
    if (rawCurrency == null || CurrencyRegistry.tryOf(rawCurrency) == null) {
      hasSchemaGaps = true;
    }
    final currencyCode = CurrencyRegistry.tryOf(rawCurrency)?.code ??
        CurrencyRegistry.defaultPrimaryCode;

    final amountProp = props[NotionSchema.amount]?['number'] as num?;
    if (amountProp == null || amountProp < 0) {
      throw const FormatException(
        'Missing or invalid amount field (${NotionSchema.amount})',
      );
    }
    final money = MoneyInputParser.fromMajorNum(amountProp, currencyCode);

    // 4. Note
    final note = _extractPlainText(props[NotionSchema.note]?['rich_text']);

    // 5. Explicit type or exchange detection
    final rawType = props[NotionSchema.type]?['select']?['name']?.toString();
    if (rawType == null || rawType.isEmpty) {
      hasSchemaGaps = true;
    }

    final rawCategory =
        props[NotionSchema.category]?['select']?['name']?.toString() ??
            _extractPlainText(props[NotionSchema.category]?['rich_text']);

    if (rawType == TransactionType.exchange.name) {
      final rawCounterCurrency =
          props[NotionSchema.counterCurrency]?['select']?['name']?.toString();
      final counterAmountProp =
          props[NotionSchema.counterAmount]?['number'] as num?;
      final counterCode = CurrencyRegistry.tryOf(rawCounterCurrency)?.code;
      if (counterCode == null ||
          !money.isPositive ||
          counterAmountProp == null ||
          counterAmountProp <= 0 ||
          counterCode == currencyCode) {
        throw const FormatException('Invalid exchange fields in Notion page');
      }
      if (rawCategory != NotionSchema.exchangeCategoryName) {
        hasSchemaGaps = true;
      }
      final received =
          MoneyInputParser.fromMajorNum(counterAmountProp, counterCode);
      return NotionRemoteRecord(
        transaction: TransactionModel.exchange(
          notionId: dto.id,
          title: title,
          spent: money,
          received: received,
          date: date,
          note: note,
        ),
        lastEditedTime: dto.lastEditedTime,
        hasSchemaGaps: hasSchemaGaps,
      );
    }

    // 6. Category
    if (availableCategories.isEmpty) {
      throw const FormatException('No categories available in the system');
    }

    CategoryModel matched;
    if (rawCategory != null) {
      matched = availableCategories.firstWhere(
        (c) => c.name.toLowerCase() == rawCategory.toLowerCase(),
        orElse: () => availableCategories.firstWhere(
          (c) => c.name == '其他',
          orElse: () => availableCategories.first,
        ),
      );
    } else {
      hasSchemaGaps = true;
      matched = availableCategories.firstWhere(
        (c) => c.name == '其他',
        orElse: () => availableCategories.first,
      );
    }

    final resolvedType = rawType == TransactionType.income.name
        ? TransactionType.income
        : (rawType == TransactionType.expense.name
            ? TransactionType.expense
            : matched.type);

    final tx = resolvedType == TransactionType.income
        ? TransactionModel.income(
            notionId: dto.id,
            title: title,
            money: money,
            categoryId: matched.id,
            date: date,
            note: note,
          )
        : TransactionModel.expense(
            notionId: dto.id,
            title: title,
            money: money,
            categoryId: matched.id,
            date: date,
            note: note,
          );

    return NotionRemoteRecord(
      transaction: tx,
      lastEditedTime: dto.lastEditedTime,
      hasSchemaGaps: hasSchemaGaps,
    );
  }

  /// 便捷方法：直接解析為 [TransactionModel]。
  static TransactionModel toTransactionModel(
    NotionPageDto dto,
    List<CategoryModel> availableCategories,
  ) {
    return toRemoteRecord(dto, availableCategories).transaction;
  }

  static String? _extractPlainText(dynamic richTextList) {
    if (richTextList is! List || richTextList.isEmpty) return null;
    final buffer = StringBuffer();
    for (final span in richTextList) {
      if (span is Map) {
        final text = span['plain_text']?.toString();
        if (text != null) {
          buffer.write(text);
        }
      }
    }
    final result = buffer.toString().trim();
    return result.isEmpty ? null : result;
  }
}
