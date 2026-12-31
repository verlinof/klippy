import 'package:material_ui/material_ui.dart';

/// Warm Notion-inspired Dark color tokens for Klippy.
///
/// Built on warm charcoal surfaces (`#191919` / `#202020`) with crisp hairline
/// borders (`#323232` / `#424242`) so every input, control, and ledger block
/// reads clearly without cold blue-grey wash.
abstract final class AppColors {
  // Warm charcoal canvas & tonal elevation (Notion Dark).
  static const Color background = Color(0xFF191919);
  static const Color surface = Color(0xFF202020);
  static const Color elevated = Color(0xFF282828);
  static const Color inputFill = Color(0xFF242424);
  static const Color border = Color(0xFF323232);
  static const Color inputBorder = Color(0xFF424242);

  // Warm paper-like typography hierarchy (>= 4.5:1 contrast).
  static const Color textPrimary = Color(0xFFECECEB);
  static const Color textSecondary = Color(0xFF9B9A97);
  static const Color iconMuted = Color(0xFFC9C8C4);

  // Notion editorial blue accent (solid for primary CTAs, bright for text/focus).
  static const Color accent = Color(0xFF529CCA);
  static const Color accentSolid = Color(0xFF2383E2);
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color accentSoft = Color(0xFF1D2D3B);

  // Notion muted semantic tints.
  static const Color inflow = Color(0xFF4DAB9A);
  static const Color inflowSoft = Color(0xFF1D312C);

  static const Color warning = Color(0xFFE2A93B);
  static const Color warningSoft = Color(0xFF342A18);

  static const Color danger = Color(0xFFE06C65);
  static const Color dangerSoft = Color(0xFF362020);
}
