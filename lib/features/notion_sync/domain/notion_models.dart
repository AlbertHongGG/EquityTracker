import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class NotionPageDto {
  final String id;
  final Map<String, dynamic> properties;

  NotionPageDto({required this.id, required this.properties});

  factory NotionPageDto.fromJson(Map<String, dynamic> json) {
    return NotionPageDto(
      id: json['id'] as String,
      properties: json['properties'] as Map<String, dynamic>? ?? {},
    );
  }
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

  /// 將遠端 [NotionPageDto] 解析為 [TransactionModel]。
  static TransactionModel toTransactionModel(
    NotionPageDto dto,
    List<CategoryModel> availableCategories,
  ) {
    final props = dto.properties;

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
    final rawCurrency = props[NotionSchema.currency]?['select']?['name']?.toString();
    final currencyCode =
        CurrencyRegistry.tryOf(rawCurrency)?.code ?? CurrencyRegistry.defaultPrimaryCode;

    final amountProp = props[NotionSchema.amount]?['number'] as num?;
    if (amountProp == null || amountProp <= 0) {
      throw const FormatException('Missing or invalid amount field (${NotionSchema.amount})');
    }
    final money = MoneyInputParser.fromMajorNum(amountProp, currencyCode);

    // 4. Note
    final note = _extractPlainText(props[NotionSchema.note]?['rich_text']);

    // 5. Explicit type or exchange detection
    final rawType = props[NotionSchema.type]?['select']?['name']?.toString();
    if (rawType == TransactionType.exchange.name) {
      final rawCounterCurrency =
          props[NotionSchema.counterCurrency]?['select']?['name']?.toString();
      final counterAmountProp = props[NotionSchema.counterAmount]?['number'] as num?;
      final counterCode = CurrencyRegistry.tryOf(rawCounterCurrency)?.code;
      if (counterCode == null ||
          counterAmountProp == null ||
          counterAmountProp <= 0 ||
          counterCode == currencyCode) {
        throw const FormatException('Invalid exchange fields in Notion page');
      }
      final received =
          MoneyInputParser.fromMajorNum(counterAmountProp, counterCode);
      return TransactionModel.exchange(
        notionId: dto.id,
        title: title,
        spent: money,
        received: received,
        date: date,
        note: note,
      );
    }

    // 6. Category
    String? catName = props[NotionSchema.category]?['select']?['name']?.toString();
    catName ??= _extractPlainText(props[NotionSchema.category]?['rich_text']);

    if (availableCategories.isEmpty) {
      throw const FormatException('No categories available in the system');
    }

    CategoryModel matched;
    if (catName != null) {
      matched = availableCategories.firstWhere(
        (c) => c.name.toLowerCase() == catName!.toLowerCase(),
        orElse: () => availableCategories.firstWhere(
          (c) => c.name == '其他',
          orElse: () => availableCategories.first,
        ),
      );
    } else {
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

    return resolvedType == TransactionType.income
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
