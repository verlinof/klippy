import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/amount_text.dart';
import '../../../../core/widgets/category_icon.dart';
import '../../domain/transaction_item.dart';

/// Clean Graphite ledger row for a persisted expense, income, or transfer.
class TransactionRow extends StatelessWidget {
  const TransactionRow({
    super.key,
    required this.item,
    this.onTap,
    this.hideAmount = false,
    this.showDate = false,
    this.showDivider = false,
  });

  final TransactionItem item;
  final VoidCallback? onTap;
  final bool hideAmount;
  final bool showDate;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isIncome = item.type == 'income';
    final isTransfer = item.type == 'transfer';

    final iconKey = isTransfer ? 'transfer' : (item.categoryIconKey ?? 'other');
    final badgeBg = isIncome
        ? AppColors.inflowSoft
        : isTransfer
            ? AppColors.accentSoft
            : AppColors.elevated;
    final badgeIconColor = isIncome
        ? AppColors.inflow
        : isTransfer
            ? AppColors.accent
            : AppColors.textPrimary;
    final badgeBorder = isIncome
        ? AppColors.inflow.withValues(alpha: 0.25)
        : isTransfer
            ? AppColors.accent.withValues(alpha: 0.25)
            : AppColors.border;

    final amountColor = isIncome
        ? AppColors.inflow
        : isTransfer
            ? AppColors.textSecondary
            : AppColors.textPrimary;

    final walletLabel = isTransfer
        ? '${item.walletName ?? '-'} → ${item.toWalletName ?? '-'}'
        : (item.walletName ?? '-');
    final subtitleLabel = isTransfer
        ? walletLabel
        : '${item.categoryName ?? 'Lainnya'}, $walletLabel';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CategoryIcon.badge(
                  iconKey,
                  size: 38,
                  iconSize: 18,
                  backgroundColor: badgeBg,
                  iconColor: badgeIconColor,
                  borderColor: badgeBorder,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AmountText(
                      item.amount,
                      hidden: hideAmount,
                      showSign: !isTransfer,
                      isPositive: isIncome,
                      isNegative: !isIncome && !isTransfer,
                      color: amountColor,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (showDate) ...[
                      const SizedBox(height: 2),
                      Text(
                        DateFormatter.shortDate(item.occurredAt),
                        style: AppTypography.tabularFigures(
                          textTheme.labelSmall!,
                        ),
                      ),
                    ] else if (item.source == 'ocr') ...[
                      const SizedBox(height: 2),
                      Text(
                        'Scan',
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            indent: 64,
            endIndent: 14,
            color: AppColors.border,
          ),
      ],
    );
  }
}
