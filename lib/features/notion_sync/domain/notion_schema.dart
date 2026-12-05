/// Notion Database 屬性契約（Single Source of Truth）。
///
/// 集中管理雙向同步的所有 Notion 屬性名稱，避免欄位字串散落於 Mapper 與 API Client。
class NotionSchema {
  NotionSchema._();

  static const String title = '名稱';
  static const String type = '交易類型';
  static const String currency = '幣別';
  static const String amount = '金額';
  static const String category = '類別';
  static const String date = '時間';
  static const String counterCurrency = '換入幣別';
  static const String counterAmount = '換入金額';
  static const String note = '備註';
}
