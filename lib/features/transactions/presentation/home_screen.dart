import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/klippy_logo.dart';
import '../../../core/widgets/section_header.dart';
import '../domain/transaction_filter.dart';
import '../domain/transaction_item.dart';
import 'manual_entry_sheet.dart';
import 'widgets/transaction_row.dart';

/// Beranda (Home) tab showing active balance, monthly cashflow split, wallet
/// quick-filters, and recent date-grouped transactions.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final hideBalance = ref.watch(hideBalanceProvider).asData?.value ?? false;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final archivedNonZero =
        ref.watch(archivedNonZeroBalanceProvider).asData?.value ?? 0;
    final summaryAsync = ref.watch(monthlySummaryProvider);
    final recentAsync = ref.watch(recentTransactionsProvider);
    final scanLauncher = ref.watch(scanLauncherProvider);

    final wallets = walletsAsync.asData?.value ?? const [];
    final totalBalance = wallets.fold<int>(0, (sum, w) => sum + w.balance);
    final income = summaryAsync.asData?.value.income ?? 0;
    final expense = summaryAsync.asData?.value.expense ?? 0;
    final recent = recentAsync.asData?.value ?? const <TransactionItem>[];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.elevated,
          onRefresh: () async {
            refreshAllData(ref);
            await ref.read(activeWalletsProvider.future);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const KlippyLogo(size: 26),
                      const SizedBox(width: 9),
                      Text(
                        'Klippy',
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const Spacer(),
                      _MonthSwitcherPill(
                        label: DateFormatter.monthLabel(selectedMonth),
                        onPrevious: () =>
                            ref.read(selectedMonthProvider.notifier).previous(),
                        onNext: () =>
                            ref.read(selectedMonthProvider.notifier).next(),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Input manual',
                        onPressed: () => ManualEntrySheet.show(context),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.elevated,
                          side: const BorderSide(color: AppColors.border),
                          minimumSize: const Size(38, 38),
                        ),
                        icon: const Icon(
                          Icons.add_rounded,
                          size: 20,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Total saldo',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: () => ref
                                  .read(hideBalanceProvider.notifier)
                                  .toggle(),
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  hideBalance
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AmountText(
                          totalBalance,
                          hidden: hideBalance,
                          style: AppTypography.displayBalance,
                        ),
                        if (archivedNonZero != 0) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 13,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Belum termasuk saldo dompet diarsipkan: ',
                                  style: textTheme.labelSmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              AmountText(
                                archivedNonZero,
                                hidden: hideBalance,
                                style: textTheme.labelSmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Divider(height: 1, color: AppColors.border),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _CashflowMiniStat(
                                icon: Icons.south_west_rounded,
                                iconColor: AppColors.inflow,
                                iconBackground: AppColors.inflowSoft,
                                label: 'Pemasukan',
                                amount: income,
                                amountColor: AppColors.inflow,
                                hidden: hideBalance,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 36,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              color: AppColors.border,
                            ),
                            Expanded(
                              child: _CashflowMiniStat(
                                icon: Icons.north_east_rounded,
                                iconColor: AppColors.textPrimary,
                                iconBackground: AppColors.elevated,
                                label: 'Pengeluaran',
                                amount: expense,
                                amountColor: AppColors.textPrimary,
                                hidden: hideBalance,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (wallets.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: SectionHeader(
                      title: 'Dompet aktif',
                      trailingLabel: 'Kelola',
                      onTrailingTap: () =>
                          ref.read(selectedTabProvider.notifier).select(3),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: wallets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final wallet = wallets[index];
                        return InkWell(
                          onTap: () {
                            ref.read(historyFilterProvider.notifier).apply(
                                  TransactionFilter(
                                    month: selectedMonth,
                                    walletId: wallet.id,
                                  ),
                                );
                            ref.read(selectedTabProvider.notifier).select(1);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 132,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      CategoryIcon.resolve(wallet.kind),
                                      size: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        wallet.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelMedium?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                AmountText(
                                  wallet.balance,
                                  hidden: hideBalance,
                                  compact: true,
                                  style: textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title: 'Transaksi terbaru',
                    trailingLabel: recent.isNotEmpty ? 'Lihat semua' : null,
                    onTrailingTap: recent.isNotEmpty
                        ? () {
                            ref.read(historyFilterProvider.notifier).apply(
                                  TransactionFilter(month: selectedMonth),
                                );
                            ref.read(selectedTabProvider.notifier).select(1);
                          }
                        : null,
                    padding: const EdgeInsets.only(bottom: 10),
                  ),
                ),
              ),
              if (recentAsync.isLoading && recent.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.accent),
                  ),
                )
              else if (recent.isEmpty)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Belum ada transaksi',
                      description:
                          'Scan screenshot mutasi BNI, Mandiri, atau GoPay, atau catat transaksi pertama secara manual.',
                      primaryLabel: 'Scan mutasi',
                      primaryIcon: Icons.document_scanner_outlined,
                      onPrimaryTap: () async {
                        if (scanLauncher != null) {
                          await scanLauncher(context);
                        } else {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text('Fitur scan sedang disiapkan'),
                              ),
                            );
                        }
                      },
                      secondaryLabel: 'Input manual',
                      secondaryIcon: Icons.edit_outlined,
                      onSecondaryTap: () => ManualEntrySheet.show(context),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate(
                      _buildGroupedSections(
                        context: context,
                        items: recent,
                        hideAmount: hideBalance,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGroupedSections({
    required BuildContext context,
    required List<TransactionItem> items,
    required bool hideAmount,
  }) {
    final now = DateTime.now();
    final grouped = <String, List<TransactionItem>>{};
    for (final item in items) {
      final key = DateFormatter.dayKey(item.occurredAt);
      grouped.putIfAbsent(key, () => []).add(item);
    }

    final widgets = <Widget>[];
    final entries = grouped.entries.toList();
    for (var i = 0; i < entries.length; i++) {
      final groupItems = entries[i].value;
      final dateLabel =
          DateFormatter.groupLabel(groupItems.first.occurredAt, now);

      widgets.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: 8),
          child: Text(
            dateLabel,
            style: AppTypography.tabularFigures(
              Theme.of(context).textTheme.labelMedium!,
            ),
          ),
        ),
      );
      widgets.add(
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var j = 0; j < groupItems.length; j++)
                TransactionRow(
                  item: groupItems[j],
                  hideAmount: hideAmount,
                  showDivider: j < groupItems.length - 1,
                  onTap: () => ManualEntrySheet.show(
                    context,
                    existing: groupItems[j],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return widgets;
  }
}

class _MonthSwitcherPill extends StatelessWidget {
  const _MonthSwitcherPill({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onPrevious,
            borderRadius: BorderRadius.circular(999),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            label,
            style: AppTypography.tabularFigures(
              const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          InkWell(
            onTap: onNext,
            borderRadius: BorderRadius.circular(999),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CashflowMiniStat extends StatelessWidget {
  const _CashflowMiniStat({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.label,
    required this.amount,
    required this.amountColor,
    required this.hidden,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String label;
  final int amount;
  final Color amountColor;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: iconBackground,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: textTheme.labelSmall,
              ),
              const SizedBox(height: 2),
              AmountText(
                amount,
                hidden: hidden,
                color: amountColor,
                style: textTheme.titleMedium?.copyWith(fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
