import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';

/// 純函式預設分類解析器：確保 Payment Capture 永遠指向合法且啟用中的支出分類 ID。
class CaptureDefaultCategoryResolver {
  CaptureDefaultCategoryResolver._();

  static const List<String> _preferredNames = ['信用卡', '其他'];

  /// 解析出有效的預設支出分類 ID。
  ///
  /// 優先順序：
  /// 1. [currentCategoryId] 若存在於 [categories] 且為啟用中的支出分類，則保留。
  /// 2. 依序尋找名為 `信用卡`、`其他` 且啟用中的支出分類。
  /// 3. 第一個啟用中的支出分類（依 [categories] 既定排序）。
  static String? resolveDefaultCategoryId(
    List<CategoryModel> categories,
    String? currentCategoryId,
  ) {
    final enabledExpenses = categories
        .where((c) => c.type == TransactionType.expense && c.isEnabled)
        .toList(growable: false);
    if (enabledExpenses.isEmpty) return null;

    if (currentCategoryId != null && currentCategoryId.isNotEmpty) {
      for (final category in enabledExpenses) {
        if (category.id == currentCategoryId) {
          return category.id;
        }
      }
    }

    for (final name in _preferredNames) {
      for (final category in enabledExpenses) {
        if (category.name == name) {
          return category.id;
        }
      }
    }

    return enabledExpenses.first.id;
  }
}
