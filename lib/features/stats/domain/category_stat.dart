import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';

class CategoryStat {
  final CategoryModel category;
  final Money totalMoney;
  final double percentage;

  const CategoryStat({
    required this.category,
    required this.totalMoney,
    required this.percentage,
  });
}
