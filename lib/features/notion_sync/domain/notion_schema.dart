/// Notion API 支援的資料庫屬性型別契約。
enum NotionPropertyType {
  title('title', 'Title'),
  select('select', 'Select'),
  number('number', 'Number'),
  date('date', 'Date'),
  richText('rich_text', 'Text');

  final String apiType;
  final String displayName;

  const NotionPropertyType(this.apiType, this.displayName);
}

/// Notion Database 屬性契約（Single Source of Truth）。
///
/// 集中管理雙向同步的所有 Notion 屬性名稱、型別規格與 Schema 版本號。
/// 每次擴充或變更遠端欄位時，遞增 [currentVersion] 即可觸發既有資料自動補齊。
class NotionSchema {
  NotionSchema._();

  static const int currentVersion = 2;
  static const String exchangeCategoryName = '換匯';

  static const String title = '名稱';
  static const String type = '交易類型';
  static const String currency = '幣別';
  static const String amount = '金額';
  static const String category = '類別';
  static const String date = '時間';
  static const String counterCurrency = '換入幣別';
  static const String counterAmount = '換入金額';
  static const String note = '備註';

  static const Map<String, NotionPropertyType> requiredProperties = {
    title: NotionPropertyType.title,
    type: NotionPropertyType.select,
    currency: NotionPropertyType.select,
    amount: NotionPropertyType.number,
    category: NotionPropertyType.select,
    date: NotionPropertyType.date,
    counterCurrency: NotionPropertyType.select,
    counterAmount: NotionPropertyType.number,
    note: NotionPropertyType.richText,
  };
}
