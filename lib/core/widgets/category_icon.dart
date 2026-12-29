import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Maps persisted `icon_key` strings to Material icons without storing raw
/// code points in SQLite.
abstract final class CategoryIcon {
  static IconData resolve(String iconKey) {
    return switch (iconKey) {
      'food' => Icons.restaurant_outlined,
      'shopping' => Icons.shopping_bag_outlined,
      'transport' => Icons.directions_car_outlined,
      'bills' => Icons.receipt_long_outlined,
      'entertainment' => Icons.movie_outlined,
      'health' => Icons.medical_services_outlined,
      'education' => Icons.school_outlined,
      'salary' => Icons.payments_outlined,
      'bonus' => Icons.card_giftcard_outlined,
      'refund' => Icons.replay_outlined,
      'transfer' => Icons.swap_horiz_rounded,
      'wallet' => Icons.account_balance_wallet_outlined,
      'bank' => Icons.account_balance_outlined,
      'ewallet' => Icons.smartphone_outlined,
      'cash' => Icons.money_outlined,
      _ => Icons.category_outlined,
    };
  }

  static Widget badge(
    String iconKey, {
    double size = 38,
    double iconSize = 19,
    Color backgroundColor = AppColors.elevated,
    Color iconColor = AppColors.textPrimary,
    Color? borderColor,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor ?? AppColors.border),
      ),
      child: Icon(resolve(iconKey), size: iconSize, color: iconColor),
    );
  }
}
