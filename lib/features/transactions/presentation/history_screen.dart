import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/empty_state.dart';
import '../../categories/domain/category.dart';
import '../../wallets/domain/wallet.dart';
import '../domain/transaction_item.dart';
import 'manual_entry_sheet.dart';
import 'widgets/transaction_row.dart';

/// Riwayat (History) tab with month toggle, search, type chips, wallet &
/// category filter sheet, date-grouped daily subtotals, and swipe-to-delete
/// with Undo.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openFilterSheet() async {
    final filter = ref.read(historyFilterProvider);
    final wallets = ref.read(allWalletsProvider).asData?.value ?? const [];
    final categories = ref.read(categoriesProvider).asData?.value ?? const [];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _HistoryFilterSheet(
        initialWalletId: filter.walletId,
        initialCategoryId: filter.categoryId,
        wallets: wallets,
        categories: categories,
        onApply: (walletId, categoryId) {
          final notifier = ref.read(historyFilterProvider.notifier);
          notifier.setWallet(walletId);
          notifier.setCategory(categoryId);
        },
      ),
    );
  }

  Future<void> _deleteWithUndo(TransactionItem item) async {
    final repo = ref.read(transactionRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.deleteTransaction(item.id);
    refreshAllData(ref);

    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Transaksi "${item.title}" dihapus'),
          action: SnackBarAction(
            label: 'Urungkan',
            onPressed: () async {
              await repo.restoreTransaction(item);
              refreshAllData(ref);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final filter = ref.watch(historyFilterProvider);
    final hideBalance = ref.watch(hideBalanceProvider).asData?.value ?? false;
    final txAsync = ref.watch(historyTransactionsProvider);
    final wallets = ref.watch(allWalletsProvider).asData?.value ?? const [];
    final categories = ref.watch(categoriesProvider).asData?.value ?? const [];

    final transactions = txAsync.asData?.value ?? const <TransactionItem>[];
    final activeWalletName = filter.walletId == null
        ? null
        : wallets
            .where((w) => w.id == filter.walletId)
            .map((w) => w.name)
            .firstOrNull;
    final activeCategoryName = filter.categoryId == null
        ? null
        : categories
            .where((c) => c.id == filter.categoryId)
            .map((c) => c.name)
            .firstOrNull;
    final hasSheetFilters =
        filter.walletId != null || filter.categoryId != null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  Text('Riwayat', style: textTheme.headlineSmall),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Filter dompet & kategori',
                    onPressed: _openFilterSheet,
                    style: IconButton.styleFrom(
                      backgroundColor: hasSheetFilters
                          ? AppColors.accentSoft
                          : AppColors.elevated,
                      side: BorderSide(
                        color: hasSheetFilters
                            ? AppColors.accent
                            : AppColors.border,
                      ),
                      minimumSize: const Size(38, 38),
                    ),
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: hasSheetFilters
                          ? AppColors.accent
                          : AppColors.textPrimary,
                    ),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  if (filter.month != null)
                    Container(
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
                            onTap: () => ref
                                .read(historyFilterProvider.notifier)
                                .previousMonth(),
                            borderRadius: BorderRadius.circular(999),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(
                                Icons.chevron_left_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            DateFormatter.monthLabel(filter.month!),
                            style: AppTypography.tabularFigures(
                              textTheme.labelMedium!.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => ref
                                .read(historyFilterProvider.notifier)
                                .nextMonth(),
                            borderRadius: BorderRadius.circular(999),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (filter.month != null) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(
                      filter.month == null ? 'Semua bulan aktif' : 'Semua bulan',
                    ),
                    selected: filter.month == null,
                    onSelected: (selected) {
                      final notifier = ref.read(historyFilterProvider.notifier);
                      if (selected) {
                        notifier.setMonth(null);
                      } else {
                        notifier.setMonth(ref.read(selectedMonthProvider));
                      }
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: _searchController,
                onChanged: (value) =>
                    ref.read(historyFilterProvider.notifier).setQuery(value),
                decoration: InputDecoration(
                  hintText: 'Cari judul atau catatan',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: (filter.query ?? '').isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(historyFilterProvider.notifier)
                                .setQuery('');
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                        )
                      : null,
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                children: [
                  _TypeChip(
                    label: 'Semua',
                    selected: filter.type == null,
                    onSelected: () =>
                        ref.read(historyFilterProvider.notifier).setType(null),
                  ),
                  const SizedBox(width: 8),
                  _TypeChip(
                    label: 'Keluar',
                    selected: filter.type == 'expense',
                    onSelected: () => ref
                        .read(historyFilterProvider.notifier)
                        .setType('expense'),
                  ),
                  const SizedBox(width: 8),
                  _TypeChip(
                    label: 'Masuk',
                    selected: filter.type == 'income',
                    onSelected: () => ref
                        .read(historyFilterProvider.notifier)
                        .setType('income'),
                  ),
                  const SizedBox(width: 8),
                  _TypeChip(
                    label: 'Transfer',
                    selected: filter.type == 'transfer',
                    onSelected: () => ref
                        .read(historyFilterProvider.notifier)
                        .setType('transfer'),
                  ),
                ],
              ),
            ),
            if (activeWalletName != null || activeCategoryName != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (activeWalletName != null)
                        InputChip(
                          label: Text('Dompet: $activeWalletName'),
                          backgroundColor: AppColors.accentSoft,
                          side: const BorderSide(color: AppColors.accent),
                          labelStyle: textTheme.labelMedium?.copyWith(
                            color: AppColors.accent,
                          ),
                          deleteIconColor: AppColors.accent,
                          onDeleted: () => ref
                              .read(historyFilterProvider.notifier)
                              .setWallet(null),
                        ),
                      if (activeCategoryName != null)
                        InputChip(
                          label: Text('Kategori: $activeCategoryName'),
                          backgroundColor: AppColors.accentSoft,
                          side: const BorderSide(color: AppColors.accent),
                          labelStyle: textTheme.labelMedium?.copyWith(
                            color: AppColors.accent,
                          ),
                          deleteIconColor: AppColors.accent,
                          onDeleted: () => ref
                              .read(historyFilterProvider.notifier)
                              .setCategory(null),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: txAsync.isLoading && transactions.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.accent),
                    )
                  : transactions.isEmpty
                      ? EmptyState(
                          icon: Icons.filter_list_off_rounded,
                          title: 'Tidak ada transaksi',
                          description: filter.hasActiveFilters
                              ? 'Tidak ada transaksi yang cocok dengan filter saat ini.'
                              : 'Belum ada transaksi tercatat pada periode ini.',
                          primaryLabel: filter.hasActiveFilters
                              ? 'Reset filter'
                              : 'Input manual',
                          primaryIcon: filter.hasActiveFilters
                              ? Icons.refresh_rounded
                              : Icons.edit_outlined,
                          onPrimaryTap: () {
                            if (filter.hasActiveFilters) {
                              _searchController.clear();
                              ref
                                  .read(historyFilterProvider.notifier)
                                  .resetFilters();
                            } else {
                              ManualEntrySheet.show(context);
                            }
                          },
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                          children: _buildGroupedLedger(
                            context: context,
                            items: transactions,
                            hideAmount: hideBalance,
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroupedLedger({
    required BuildContext context,
    required List<TransactionItem> items,
    required bool hideAmount,
  }) {
    final textTheme = Theme.of(context).textTheme;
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
      final label = DateFormatter.groupLabel(groupItems.first.occurredAt, now);

      var dailyNet = 0;
      for (final tx in groupItems) {
        if (tx.type == 'income') {
          dailyNet += tx.amount;
        } else if (tx.type == 'expense') {
          dailyNet -= tx.amount;
        }
      }

      widgets.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 16, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.tabularFigures(textTheme.labelMedium!),
                ),
              ),
              if (dailyNet != 0)
                AmountText(
                  dailyNet,
                  hidden: hideAmount,
                  showSign: dailyNet > 0,
                  isPositive: dailyNet > 0,
                  isNegative: dailyNet < 0,
                  color: dailyNet > 0
                      ? AppColors.inflow
                      : AppColors.textSecondary,
                  style: textTheme.labelSmall,
                ),
            ],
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
                Dismissible(
                  key: ValueKey(groupItems[j].id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: AppColors.dangerSoft,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                          size: 20,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Hapus',
                          style: TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  onDismissed: (_) => _deleteWithUndo(groupItems[j]),
                  child: TransactionRow(
                    item: groupItems[j],
                    hideAmount: hideAmount,
                    showDivider: j < groupItems.length - 1,
                    onTap: () => ManualEntrySheet.show(
                      context,
                      existing: groupItems[j],
                    ),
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

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.accentSoft,
      side: BorderSide(
        color: selected ? AppColors.accent : AppColors.border,
      ),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        color: selected ? AppColors.accent : AppColors.textSecondary,
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _HistoryFilterSheet extends StatefulWidget {
  const _HistoryFilterSheet({
    required this.initialWalletId,
    required this.initialCategoryId,
    required this.wallets,
    required this.categories,
    required this.onApply,
  });

  final String? initialWalletId;
  final String? initialCategoryId;
  final List<Wallet> wallets;
  final List<Category> categories;
  final void Function(String? walletId, String? categoryId) onApply;

  @override
  State<_HistoryFilterSheet> createState() => _HistoryFilterSheetState();
}

class _HistoryFilterSheetState extends State<_HistoryFilterSheet> {
  String? _walletId;
  String? _categoryId;

  @override
  void initState() {
    super.initState();
    _walletId = widget.initialWalletId;
    _categoryId = widget.initialCategoryId;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Filter riwayat', style: textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _walletId = null;
                      _categoryId = null;
                    });
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Dompet', style: textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: _walletId == null,
                  onSelected: (_) => setState(() => _walletId = null),
                ),
                for (final wallet in widget.wallets)
                  ChoiceChip(
                    label: Text(
                      wallet.isArchived
                          ? '${wallet.name} (arsip)'
                          : wallet.name,
                    ),
                    selected: _walletId == wallet.id,
                    onSelected: (_) =>
                        setState(() => _walletId = wallet.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Kategori', style: textTheme.labelMedium),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Semua'),
                      selected: _categoryId == null,
                      onSelected: (_) => setState(() => _categoryId = null),
                    ),
                    for (final category in widget.categories)
                      ChoiceChip(
                        label: Text(category.name),
                        selected: _categoryId == category.id,
                        onSelected: (_) => setState(
                          () => _categoryId = category.id,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                widget.onApply(_walletId, _categoryId);
                Navigator.of(context).pop();
              },
              child: const Text('Terapkan filter'),
            ),
          ],
        ),
      ),
    );
  }
}
