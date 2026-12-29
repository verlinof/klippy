import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/currency_formatter.dart';

/// Displays whole-rupiah amounts with mandatory tabular numerals and an
/// optional privacy mask.
class AmountText extends StatelessWidget {
  const AmountText(
    this.amount, {
    super.key,
    this.hidden = false,
    this.compact = false,
    this.showSign = false,
    this.isPositive = false,
    this.isNegative = false,
    this.style,
    this.color,
    this.textAlign,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final int amount;
  final bool hidden;
  final bool compact;
  final bool showSign;
  final bool isPositive;
  final bool isNegative;
  final TextStyle? style;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? Theme.of(context).textTheme.bodyMedium!;
    final resolvedStyle = AppTypography.tabularFigures(
      color != null ? baseStyle.copyWith(color: color) : baseStyle,
    );

    final label = hidden
        ? 'Rp ••••••'
        : compact
            ? CurrencyFormatter.formatCompactIdr(
                isNegative ? -amount.abs() : amount,
              )
            : CurrencyFormatter.formatIdr(
                amount,
                showSign: showSign,
                isPositive: isPositive,
                isNegative: isNegative,
              );

    return Text(
      label,
      style: resolvedStyle.color == null
          ? resolvedStyle.copyWith(color: AppColors.textPrimary)
          : resolvedStyle,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
