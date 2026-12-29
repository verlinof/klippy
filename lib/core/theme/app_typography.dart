import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Offline-safe typography scale using the platform sans font with
/// tabular numeral helpers for aligned monetary and date values.
abstract final class AppTypography {
  static const List<FontFeature> tabularFeatureList = [
    FontFeature.tabularFigures(),
  ];

  /// Returns a copy of [style] with tabular numerals enabled.
  static TextStyle tabularFigures(TextStyle style) {
    return style.copyWith(fontFeatures: tabularFeatureList);
  }

  /// Display style for the hero balance figure with tight tracking (-0.03em).
  static TextStyle get displayBalance => const TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.96,
        color: AppColors.textPrimary,
        fontFeatures: tabularFeatureList,
      );

  static TextTheme get textTheme => const TextTheme(
        displaySmall: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          height: 1.15,
          letterSpacing: -0.96,
          color: AppColors.textPrimary,
          fontFeatures: tabularFeatureList,
        ),
        headlineSmall: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.25,
          letterSpacing: -0.44,
          color: AppColors.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 1.3,
          letterSpacing: -0.27,
          color: AppColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.35,
          color: AppColors.textPrimary,
        ),
        titleSmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.35,
          color: AppColors.textSecondary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: AppColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: AppColors.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 1.4,
          color: AppColors.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: AppColors.textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.25,
          color: AppColors.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.2,
          color: AppColors.textSecondary,
          fontFeatures: tabularFeatureList,
        ),
      );
}
