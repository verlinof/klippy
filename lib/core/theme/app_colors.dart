import 'package:material_ui/material_ui.dart';

/// Restrained dark-neutral color tokens for Klippy, combining Worthful's
/// calm OLED-slate minimalism and monochrome primary CTAs with unmistakable
/// rounded input outlines.
abstract final class AppColors {
  // Calm matte dark canvas & tonal surface steps (hairlines over heavy shadows).
  static const Color background = Color(0xFF0E0F11);
  static const Color surface = Color(0xFF16171B);
  static const Color elevated = Color(0xFF1F2127);
  static const Color inputFill = Color(0xFF1B1C21);
  static const Color border = Color(0xFF2A2D35);
  static const Color inputBorder = Color(0xFF3A3E48);

  // Cool-neutral high-contrast typography hierarchy (>= 4.5:1).
  static const Color textPrimary = Color(0xFFF4F5F7);
  static const Color textSecondary = Color(0xFF9499A6);
  static const Color iconMuted = Color(0xFFC4C8D2);

  // Worthful-style monochrome primary CTA; disciplined cobalt reserved for
  // focus rings, active selection, and links.
  static const Color accent = Color(0xFF6B94FF);
  static const Color accentSolid = Color(0xFFF4F5F7);
  static const Color onAccent = Color(0xFF0E0F11);
  static const Color accentSoft = Color(0xFF172038);

  // Restrained semantic tints.
  static const Color inflow = Color(0xFF3CC48C);
  static const Color inflowSoft = Color(0xFF13261F);

  static const Color warning = Color(0xFFE5B150);
  static const Color warningSoft = Color(0xFF2A2212);

  static const Color danger = Color(0xFFEE6B65);
  static const Color dangerSoft = Color(0xFF2C1618);
}
