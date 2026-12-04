import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:equity_tracker/core/widgets/glass_container.dart';
import 'package:equity_tracker/features/ai/presentation/screens/ai_input_bottom_sheet.dart';
import 'package:equity_tracker/features/app/widgets/center_action_dial_button.dart';

class CustomBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;

  const CustomBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onItemTapped,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      child: GlassContainer(
        opacity: 0.1,
        blur: 20,
        borderRadius: BorderRadius.circular(30),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(context, 0, FontAwesomeIcons.wallet, 'Wallet'),
              _buildNavItem(context, 1, FontAwesomeIcons.chartPie, 'Analysis'),
              CenterActionDialButton(
                onActivate: (mode) => context.push(mode.routePath),
                onLongPress: () => showAiInputBottomSheet(context),
              ),
              _buildNavItem(context, 2, FontAwesomeIcons.repeat, 'Recurring'),
              _buildNavItem(context, 3, FontAwesomeIcons.gear, 'Settings'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    int index,
    dynamic icon,
    String label,
  ) {
    final isSelected = selectedIndex == index;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onItemTapped(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(10),
        decoration: isSelected
            ? BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(15),
              )
            : null,
        child: icon is IconData
            ? Icon(
                icon,
                color: isSelected ? Theme.of(context).primaryColor : Colors.grey,
                size: 20,
              )
            : FaIcon(
                icon,
                color: isSelected ? Theme.of(context).primaryColor : Colors.grey,
                size: 20,
              ),
      ),
    );
  }
}
