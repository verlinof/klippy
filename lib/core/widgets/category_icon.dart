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

/// Maps persisted `icon_key` strings to outlined Material icons paired with
/// restrained, color-coded muted tints so categories are scannable at a glance.
abstract final class CategoryIcon {
  // Calm muted tones tuned for Klippy's dark neutral surface (#16171B).
  static const _amber = CategoryIconTone(
    background: Color(0xFF2B2116),
    foreground: Color(0xFFE59A4C),
    border: Colors.transparent,
  );
  static const _coffee = CategoryIconTone(
    background: Color(0xFF292019),
    foreground: Color(0xFFD69A6B),
    border: Colors.transparent,
  );
  static const _emerald = CategoryIconTone(
    background: AppColors.inflowSoft,
    foreground: AppColors.inflow,
    border: Colors.transparent,
  );
  static const _cyan = CategoryIconTone(
    background: Color(0xFF132528),
    foreground: Color(0xFF4DB8C4),
    border: Colors.transparent,
  );
  static const _cobalt = CategoryIconTone(
    background: AppColors.accentSoft,
    foreground: AppColors.accent,
    border: Colors.transparent,
  );
  static const _violet = CategoryIconTone(
    background: Color(0xFF211B33),
    foreground: Color(0xFF9F82F5),
    border: Colors.transparent,
  );
  static const _rose = CategoryIconTone(
    background: Color(0xFF2C191B),
    foreground: Color(0xFFE87A82),
    border: Colors.transparent,
  );
  static const _yellow = CategoryIconTone(
    background: AppColors.warningSoft,
    foreground: AppColors.warning,
    border: Colors.transparent,
  );
  static const _neutral = CategoryIconTone(
    background: AppColors.elevated,
    foreground: AppColors.iconMuted,
    border: Colors.transparent,
  );

  static IconData resolve(String iconKey) {
    return switch (iconKey) {
      'food' => Icons.restaurant_outlined,
      'drink' => Icons.local_cafe_outlined,
      'snack' => Icons.cookie_outlined,
      'groceries' => Icons.local_grocery_store_outlined,
      'shopping' => Icons.shopping_bag_outlined,
      'clothes' => Icons.checkroom_outlined,
      'gift' => Icons.card_giftcard_outlined,
      'transport' => Icons.directions_car_outlined,
      'motorcycle' => Icons.two_wheeler_outlined,
      'fuel' => Icons.local_gas_station_outlined,
      'travel' => Icons.flight_outlined,
      'bills' => Icons.receipt_long_outlined,
      'electricity' => Icons.bolt_outlined,
      'internet' => Icons.wifi_outlined,
      'phone' => Icons.smartphone_outlined,
      'home' => Icons.home_outlined,
      'entertainment' => Icons.movie_outlined,
      'game' => Icons.sports_esports_outlined,
      'music' => Icons.music_note_outlined,
      'health' => Icons.medical_services_outlined,
      'fitness' => Icons.fitness_center_outlined,
      'education' => Icons.school_outlined,
      'pets' => Icons.pets_outlined,
      'salary' => Icons.payments_outlined,
      'bonus' => Icons.workspace_premium_outlined,
      'investment' => Icons.trending_up_outlined,
      'refund' => Icons.replay_outlined,
      'savings' => Icons.savings_outlined,
      'transfer' => Icons.swap_horiz_outlined,
      'wallet' => Icons.account_balance_wallet_outlined,
      'bank' => Icons.account_balance_outlined,
      'ewallet' => Icons.smartphone_outlined,
      'cash' => Icons.money_outlined,
      _ => Icons.category_outlined,
    };
  }

  /// Restrained color-coded tonal defaults for each icon key.
  static CategoryIconTone tone(String iconKey) {
    return switch (iconKey) {
      'food' || 'fuel' => _amber,
      'drink' || 'snack' => _coffee,
      'groceries' || 'salary' || 'savings' || 'investment' => _emerald,
      'refund' || 'internet' || 'travel' => _cyan,
      'transport' || 'motorcycle' || 'transfer' || 'education' || 'phone' =>
        _cobalt,
      'entertainment' || 'game' || 'music' || 'clothes' => _violet,
      'shopping' || 'health' || 'gift' || 'pets' => _rose,
      'bills' || 'electricity' || 'bonus' => _yellow,
      _ => _neutral,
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
        borderRadius: BorderRadius.circular(10),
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
