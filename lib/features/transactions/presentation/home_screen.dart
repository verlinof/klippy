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
import '../../../core/widgets/month_switcher.dart';
import '../../../core/widgets/section_header.dart';
import '../domain/transaction_filter.dart';
import '../domain/transaction_item.dart';
import 'manual_entry_sheet.dart';
import 'widgets/transaction_row.dart';

/// Beranda (Home) tab designed as an open, calm Obsidian ledger:
/// unboxed hero balance directly on the canvas, shared month stepper,
/// flat wallet strip, and hairline-divided date-grouped transactions.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final hideBalance = ref.watch(hideBalanceProvider).value ?? false;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final archivedNonZero =
        ref.watch(archivedNonZeroBalanceProvider).value ?? 0;
    final summaryAsync = ref.watch(monthlySummaryProvider);
    final recentAsync = ref.watch(recentTransactionsProvider);
    final scanLauncher = ref.watch(scanLauncherProvider);

    final wallets = walletsAsync.value ?? const [];
    final totalBalance = wallets.fold<int>(0, (sum, w) => sum + w.balance);
    final income = summaryAsync.value?.income ?? 0;
    final expense = summaryAsync.value?.expense ?? 0;
    final recent = recentAsync.value ?? const <TransactionItem>[];

    final now = DateTime.now();
    final isCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final monthLabel = DateFormatter.monthLabel(selectedMonth);
    final transactionsTitle =
        isCurrentMonth ? 'Transaksi terbaru' : 'Transaksi $monthLabel';

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.surface,
          onRefresh: () async {
            refreshAllData(ref);
            await ref.read(activeWalletsProvider.future);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const KlippyLogo(size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'Klippy',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const Spacer(),
                      MonthSwitcher(
                        label: monthLabel,
                        onPrevious: () =>
                            ref.read(selectedMonthProvider.notifier).previous(),
                        onNext: () =>
                            ref.read(selectedMonthProvider.notifier).next(),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Input manual',
                        onPressed: () => ManualEntrySheet.show(context),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        icon: const Icon(
                          Icons.add_outlined,
                          size: 22,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                sliver: SliverToBoxAdapter(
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
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: hideBalance
                                ? 'Tampilkan saldo'
                                : 'Sembunyikan saldo',
                            onPressed: () => ref
                                .read(hideBalanceProvider.notifier)
                                .toggle(),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: Icon(
                              hideBalance
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 17,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AmountText(
                        totalBalance,
                        hidden: hideBalance,
                        style: AppTypography.displayBalance.copyWith(
                          fontSize: 36,
                          letterSpacing: -1.1,
                        ),
                      ),
                      if (archivedNonZero != 0) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Di luar dompet diarsipkan: ',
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
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _CashflowInlineStat(
                                label: 'Pemasukan',
                                amount: income,
                                color: AppColors.inflow,
                                hidden: hideBalance,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 30,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              color: AppColors.border,
                            ),
                            Expanded(
                              child: _CashflowInlineStat(
                                label: 'Pengeluaran',
                                amount: expense,
                                color: AppColors.textPrimary,
                                hidden: hideBalance,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (wallets.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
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
                    height: 68,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: wallets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final wallet = wallets[index];
                        return Material(
                          color: AppColors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              ref.read(historyFilterProvider.notifier).apply(
                                    TransactionFilter(
                                      month: selectedMonth,
                                      walletId: wallet.id,
                                    ),
                                  );
                              ref.read(selectedTabProvider.notifier).select(1);
                            },
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 132),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        CategoryIcon.resolve(wallet.kind),
                                        size: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 120),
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
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 6),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title: transactionsTitle,
                    trailingLabel: recent.isNotEmpty ? 'Lihat semua' : null,
                    onTrailingTap: recent.isNotEmpty
                        ? () {
                            ref.read(historyFilterProvider.notifier).apply(
                                  TransactionFilter(month: selectedMonth),
                                );
                            ref.read(selectedTabProvider.notifier).select(1);
                          }
                        : null,
                    padding: EdgeInsets.zero,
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
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Belum ada transaksi',
                    description: isCurrentMonth
                        ? 'Scan screenshot mutasi BNI, Mandiri, atau GoPay, atau catat transaksi pertama secara manual.'
                        : 'Belum ada transaksi pada $monthLabel. Scan screenshot mutasi atau catat secara manual.',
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
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 28),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate(
                      _buildGroupedSections(
                        context: context,
                        items: recent,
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
          padding: EdgeInsets.fromLTRB(20, i == 0 ? 8 : 20, 20, 4),
          child: Text(
            dateLabel,
            style: AppTypography.tabularFigures(
              Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ),
      );
      for (var j = 0; j < groupItems.length; j++) {
        widgets.add(
          TransactionRow(
            item: groupItems[j],
            horizontalPadding: 20,
            showDivider: j < groupItems.length - 1,
            onTap: () => ManualEntrySheet.show(
              context,
              existing: groupItems[j],
            ),
          ),
        );
      }
    }
    return widgets;
  }
}

class _CashflowInlineStat extends StatelessWidget {
  const _CashflowInlineStat({
    required this.label,
    required this.amount,
    required this.color,
    required this.hidden,
  });

  final String label;
  final int amount;
  final Color color;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 3),
        AmountText(
          amount,
          hidden: hidden,
          color: color,
          style: textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
