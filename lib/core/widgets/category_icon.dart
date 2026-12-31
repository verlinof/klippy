import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Tonal palette for a category or wallet badge.
final class CategoryIconTone {
  const CategoryIconTone({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;
}

/// Maps persisted `icon_key` strings to consistent outlined Material icons.
///
/// Badges stay deliberately neutral and borderless so amounts, titles, and
/// semantic state indicators carry the visual hierarchy instead of rainbow
/// icon boxes.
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
      'transfer' => Icons.swap_horiz_outlined,
      'wallet' => Icons.account_balance_wallet_outlined,
      'bank' => Icons.account_balance_outlined,
      'ewallet' => Icons.smartphone_outlined,
      'cash' => Icons.money_outlined,
      _ => Icons.category_outlined,
    };
  }

  /// Restrained tonal defaults used when no explicit state color is needed.
  static CategoryIconTone tone(String iconKey) {
    return switch (iconKey) {
      'salary' || 'refund' => const CategoryIconTone(
          background: AppColors.inflowSoft,
          foreground: AppColors.inflow,
          border: Colors.transparent,
        ),
      'transfer' => const CategoryIconTone(
          background: AppColors.accentSoft,
          foreground: AppColors.accent,
          border: Colors.transparent,
        ),
      _ => const CategoryIconTone(
          background: AppColors.elevated,
          foreground: AppColors.iconMuted,
          border: Colors.transparent,
        ),
    };
  }

  static Widget badge(
    String iconKey, {
    double size = 38,
    double iconSize = 18,
    Color? backgroundColor,
    Color? iconColor,
    Color? borderColor,
  }) {
    final resolvedTone = tone(iconKey);
    final resolvedBorder = borderColor;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? resolvedTone.background,
        borderRadius: BorderRadius.circular(9),
        border: resolvedBorder != null && resolvedBorder != Colors.transparent
            ? Border.all(color: resolvedBorder)
            : null,
      ),
      child: Icon(
        resolve(iconKey),
        size: iconSize,
        color: iconColor ?? resolvedTone.foreground,
      ),
    );
  }
}
