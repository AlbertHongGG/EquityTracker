import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';

class CategoryProgressItem extends StatelessWidget {
  final CategoryModel category;
  final Money totalMoney;
  final double percent;
  final VoidCallback onTap;

  const CategoryProgressItem({
    super.key,
    required this.category,
    required this.totalMoney,
    required this.percent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: category.color.withValues(alpha: 0.2),
        child: Icon(category.iconData, color: category.color, size: 20),
      ),
      title: Text(category.name),
      subtitle: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: percent),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) {
          return LinearProgressIndicator(
            value: value,
            backgroundColor: Colors.grey.withValues(alpha: 0.1),
            color: category.color,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
          );
        },
      ),
      trailing: Text(
        CurrencyFormatter.format(totalMoney),
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
      onTap: onTap,
    );
  }
}
