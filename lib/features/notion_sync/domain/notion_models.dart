import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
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
  /// Maps a NotionPageDto to a TransactionModel using the multi-currency Notion schema.
  static TransactionModel toTransactionModel(
    NotionPageDto dto,
    List<CategoryModel> availableCategories,
  ) {
    final props = dto.properties;

    // 1. Title
    var title = 'Notion Import';
    final nameProp = props['名稱']?['title'];
    if (nameProp != null && (nameProp as List).isNotEmpty) {
      title = nameProp[0]['plain_text'] as String? ?? 'Notion Import';
    }

    // 2. Date
    final dateProp = props['時間']?['date']?['start'];
    if (dateProp == null) {
      throw const FormatException('Missing date field (時間)');
    }
    final date = NotionDateCodec.parseNotionDateToLocal(dateProp.toString());

    // 3. Currency & Amount
    final rawCurrency = props['幣別']?['select']?['name']?.toString();
    final currencyCode =
        CurrencyRegistry.tryOf(rawCurrency)?.code ?? CurrencyRegistry.defaultPrimaryCode;

    final amountProp = props['金額']?['number'] as num?;
    if (amountProp == null || amountProp <= 0) {
      throw const FormatException('Missing or invalid amount field (金額)');
    }
    final money = MoneyInputParser.fromMajorNum(amountProp, currencyCode);

    // 4. Explicit type or exchange detection
    final rawType = props['交易類型']?['select']?['name']?.toString();
    if (rawType == TransactionType.exchange.name) {
      final rawCounterCurrency = props['換入幣別']?['select']?['name']?.toString();
      final counterAmountProp = props['換入金額']?['number'] as num?;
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
      );
    }

    // 5. Category
    String? catName = props['類別']?['select']?['name']?.toString();
    if (catName == null) {
      final richText = props['類別']?['rich_text'];
      if (richText != null && (richText as List).isNotEmpty) {
        catName = richText[0]['plain_text']?.toString();
      }
    }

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
          )
        : TransactionModel.expense(
            notionId: dto.id,
            title: title,
            money: money,
            categoryId: matched.id,
            date: date,
          );
  }
}
