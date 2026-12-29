import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/csv_exporter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../transactions/domain/transaction_filter.dart';
import '../domain/report_summary.dart';

/// Laporan (Reports) tab with monthly net cashflow summary, proportional
/// category spending breakdown, and RFC-4180 CSV export sheet.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _isExporting = false;

  Future<void> _openExportSheet() async {
    final selectedMonth = ref.read(selectedMonthProvider);
    await showModalBottomSheet<void>(
      context: context,
      builder: (_) => _ExportCsvSheet(
        monthLabel: DateFormatter.monthLabel(selectedMonth),
        onSelectMonth: () {
          Navigator.of(context).pop();
          _exportCsv(month: selectedMonth);
        },
        onSelectAll: () {
          Navigator.of(context).pop();
          _exportCsv(month: null);
        },
      ),
    );
  }

  Future<void> _exportCsv({required DateTime? month}) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    final messenger = ScaffoldMessenger.of(context);
    try {
      final rows =
          await ref.read(transactionRepositoryProvider).getExportRows(month: month);
      if (rows.isEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Belum ada transaksi untuk diekspor'),
            ),
          );
        return;
      }

      final csv = CsvExporter.serialize(rows);
      final dir = await getTemporaryDirectory();
      final suffix = month == null
          ? 'semua'
          : '${month.year}-${month.month.toString().padLeft(2, '0')}';
      final filePath = p.join(dir.path, 'klippy-laporan-$suffix.csv');
      final file = File(filePath);
      await file.writeAsString(csv, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: month == null
              ? 'Ekspor CSV Klippy (semua transaksi)'
              : 'Ekspor CSV Klippy (${DateFormatter.monthLabel(month)})',
        ),
      );
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal mengekspor CSV: $error')),
        );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final hideBalance = ref.watch(hideBalanceProvider).asData?.value ?? false;
    final summaryAsync = ref.watch(monthlySummaryProvider);

    final summary = summaryAsync.asData?.value;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              children: [
                Text('Laporan', style: textTheme.headlineSmall),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: _isExporting ? null : _openExportSheet,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    backgroundColor: AppColors.surface,
                  ),
                  icon: _isExporting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.accent,
                          ),
                        )
                      : const Icon(Icons.file_download_outlined, size: 17),
                  label: const Text(
                    'Ekspor CSV',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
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
                      onTap: () =>
                          ref.read(selectedMonthProvider.notifier).previous(),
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
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        DateFormatter.monthLabel(selectedMonth),
                        style: AppTypography.tabularFigures(
                          textTheme.labelMedium!.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () =>
                          ref.read(selectedMonthProvider.notifier).next(),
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
            ),
            const SizedBox(height: 16),
            if (summaryAsync.isLoading && summary == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              )
            else if (summary != null) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Selisih bulan ini',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    AmountText(
                      summary.net,
                      hidden: hideBalance,
                      showSign: summary.net > 0,
                      isPositive: summary.net > 0,
                      isNegative: summary.net < 0,
                      color: summary.net > 0
                          ? AppColors.inflow
                          : AppColors.textPrimary,
                      style: AppTypography.displayBalance.copyWith(fontSize: 28),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Transfer antar dompet tidak dihitung',
                      style: textTheme.labelSmall,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Divider(height: 1, color: AppColors.border),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Pemasukan', style: textTheme.labelSmall),
                              const SizedBox(height: 4),
                              AmountText(
                                summary.income,
                                hidden: hideBalance,
                                color: AppColors.inflow,
                                style: textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 32,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          color: AppColors.border,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Pengeluaran', style: textTheme.labelSmall),
                              const SizedBox(height: 4),
                              AmountText(
                                summary.expense,
                                hidden: hideBalance,
                                color: AppColors.textPrimary,
                                style: textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const SectionHeader(
                title: 'Pengeluaran per kategori',
                padding: EdgeInsets.only(bottom: 10),
              ),
              if (summary.categoryBreakdown.isEmpty)
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const EmptyState(
                    icon: Icons.bar_chart_outlined,
                    title: 'Belum ada pengeluaran',
                    description:
                        'Pengeluaran yang dicatat pada bulan ini akan dirangkum per kategori di sini.',
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < summary.categoryBreakdown.length; i++)
                        _CategoryBreakdownRow(
                          entry: summary.categoryBreakdown[i],
                          hidden: hideBalance,
                          showDivider:
                              i < summary.categoryBreakdown.length - 1,
                          onTap: () {
                            final categoryId =
                                summary.categoryBreakdown[i].categoryId;
                            ref.read(historyFilterProvider.notifier).apply(
                                  TransactionFilter(
                                    month: selectedMonth,
                                    type: 'expense',
                                    categoryId:
                                        categoryId.isEmpty ? null : categoryId,
                                  ),
                                );
                            ref.read(selectedTabProvider.notifier).select(1);
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownRow extends StatelessWidget {
  const _CategoryBreakdownRow({
    required this.entry,
    required this.hidden,
    required this.showDivider,
    required this.onTap,
  });

  final CategoryBreakdown entry;
  final bool hidden;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pct = (entry.share * 100).round();
    final clampedShare = entry.share.clamp(0.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    CategoryIcon.badge(
                      entry.iconKey,
                      size: 34,
                      iconSize: 17,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.categoryName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$pct% dari pengeluaran',
                            style: AppTypography.tabularFigures(
                              textTheme.labelSmall!,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AmountText(
                      entry.amount,
                      hidden: hidden,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 6,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Container(color: AppColors.elevated),
                        FractionallySizedBox(
                          widthFactor: clampedShare,
                          child: Container(color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            indent: 60,
            endIndent: 14,
            color: AppColors.border,
          ),
      ],
    );
  }
}

class _ExportCsvSheet extends StatelessWidget {
  const _ExportCsvSheet({
    required this.monthLabel,
    required this.onSelectMonth,
    required this.onSelectAll,
  });

  final String monthLabel;
  final VoidCallback onSelectMonth;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Ekspor CSV', style: textTheme.titleLarge),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'File mencakup kolom dompet asal dan tujuan termasuk transaksi transfer.',
                style: textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 14),
            Material(
              color: AppColors.elevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.calendar_month_outlined,
                      color: AppColors.accent,
                    ),
                    title: Text(
                      'Bulan ini ($monthLabel)',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'Ekspor hanya transaksi bulan terpilih',
                      style: textTheme.bodySmall,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onTap: onSelectMonth,
                  ),
                  const Divider(height: 1, indent: 56, color: AppColors.border),
                  ListTile(
                    leading: const Icon(
                      Icons.all_inclusive_rounded,
                      color: AppColors.inflow,
                    ),
                    title: Text(
                      'Semua transaksi',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'Ekspor seluruh riwayat termasuk dompet diarsipkan',
                      style: textTheme.bodySmall,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onTap: onSelectAll,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
