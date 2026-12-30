import 'package:material_ui/material_ui.dart';

/// Restrained Obsidian-Neutral color tokens for Klippy (Operate mode).
///
/// Color carries meaning only: neutral ink and hairline rules handle structure;
/// accent marks primary actions and active selection; emerald marks inflow;
/// red marks destructive actions and errors.
abstract final class AppColors {
  // Neutral canvas & tonal elevation (low saturation, no blue-navy wash).
  static const Color background = Color(0xFF0E1013);
  static const Color surface = Color(0xFF16191F);
  static const Color elevated = Color(0xFF1E222A);
  static const Color border = Color(0xFF252932);

  // Typography hierarchy (>= 4.5:1 contrast on background and surface).
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFF8F96A3);

  // Single restrained primary accent (actions & active selection only).
  static const Color accent = Color(0xFF4D8DFF);
  static const Color accentSoft = Color(0xFF17243A);

  // Semantic state colors.
  static const Color inflow = Color(0xFF2FB980);
  static const Color inflowSoft = Color(0xFF12261F);

  static const Color warning = Color(0xFFE0A44B);
  static const Color warningSoft = Color(0xFF2B2214);

  static const Color danger = Color(0xFFE56464);
  static const Color dangerSoft = Color(0xFF2B181A);
}
