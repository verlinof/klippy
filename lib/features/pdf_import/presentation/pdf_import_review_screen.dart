import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../scan/domain/ocr_models.dart';
import '../../scan/presentation/raw_ocr_sheet.dart';
import '../../scan/presentation/scan_row_edit_sheet.dart';
import '../../transactions/presentation/manual_entry_sheet.dart';
import '../../wallets/domain/wallet.dart';
import '../../wallets/presentation/wallet_form_sheet.dart';
import '../data/pdf_statement_service.dart';
import '../domain/bni_pdf_parser.dart';
import 'pdf_import_controller.dart';
import 'pdf_import_flow.dart';

/// Review screen for bulk-importing transactions parsed from a multi-page
/// digital PDF bank statement into an explicitly chosen wallet.
class PdfImportReviewScreen extends ConsumerStatefulWidget {
  const PdfImportReviewScreen({
    super.key,
    required this.fileName,
    required this.extractResult,
    this.referenceDate,
    this.onPickAnotherPdf,
  });

  final String fileName;
  final PdfExtractResult extractResult;
  final DateTime? referenceDate;
  final Future<({String fileName, PdfExtractResult result})?> Function(
    BuildContext context,
  )? onPickAnotherPdf;

  @override
  ConsumerState<PdfImportReviewScreen> createState() =>
      _PdfImportReviewScreenState();
}

class _PdfImportReviewScreenState extends ConsumerState<PdfImportReviewScreen> {
  String? _invalidTransferItemId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(pdfImportControllerProvider.notifier).loadFromExtractResult(
            widget.extractResult,
            fileName: widget.fileName,
            referenceDate: widget.referenceDate,
          );
    });
  }

  Future<void> _pickAnotherPdf() async {
    final override = widget.onPickAnotherPdf;
    final picked = override != null
        ? await override(context)
        : await PdfImportFlow.pickAndExtract(
            context,
            service: ref.read(pdfStatementServiceProvider),
          );
    if (picked == null || !mounted) return;
    setState(() => _invalidTransferItemId = null);
    await ref.read(pdfImportControllerProvider.notifier).loadFromExtractResult(
          picked.result,
          fileName: picked.fileName,
          referenceDate: widget.referenceDate,
        );
  }

  Future<void> _editRow(ParsedTransaction item) async {
    final sourceWalletId = ref.read(pdfImportControllerProvider).selectedWalletId;
    final updated = await ScanRowEditSheet.show(
      context,
      item: item,
      sourceWalletId: sourceWalletId,
    );
    if (updated == null || !mounted) return;
    if (_invalidTransferItemId == item.id) {
      setState(() => _invalidTransferItemId = null);
    }
    ref.read(pdfImportControllerProvider.notifier).updateItem(updated);
  }

  Future<void> _openManualEntry() async {
    final currentWalletId =
        ref.read(pdfImportControllerProvider).selectedWalletId;
    final draft = await ManualEntrySheet.show(
      context,
      initialWalletId: currentWalletId,
      returnDraftOnly: true,
    );
    if (draft == null || !mounted) return;

    String? categoryName;
    if (draft.categoryId != null) {
      final categories = ref.read(categoriesProvider).asData?.value ?? const [];
      for (final category in categories) {
        if (category.id == draft.categoryId) {
          categoryName = category.name;
          break;
        }
      }
    }

    ref.read(pdfImportControllerProvider.notifier).addManualDraft(
          draft,
          categoryName: categoryName,
        );
  }

  Future<void> _saveSelected() async {
    final messenger = ScaffoldMessenger.of(context);
    final result =
        await ref.read(pdfImportControllerProvider.notifier).saveSelected();
    if (!mounted) return;

    if (!result.success) {
      setState(() => _invalidTransferItemId = result.invalidTransferItemId);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(result.errorMessage ?? 'Gagal menyimpan transaksi.'),
          ),
        );
      return;
    }

    setState(() => _invalidTransferItemId = null);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${result.savedCount} transaksi berhasil disimpan'),
        ),
      );
    Navigator.of(context).pop(result.savedCount);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pdfImportControllerProvider);
    final walletsAsync = ref.watch(activeWalletsProvider);
    final categories = ref.watch(categoriesProvider).asData?.value ?? const [];
    final iconKeyByCategoryId = <String, String>{
      for (final category in categories) category.id: category.iconKey,
    };
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review PDF mutasi'),
            if (state.fileName.isNotEmpty)
              Text(
                state.pageCount > 0
                    ? '${state.fileName} · ${state.pageCount} halaman'
                    : state.fileName,
                style: textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          if (state.rawText.trim().isNotEmpty)
            IconButton(
              tooltip: 'Lihat teks PDF',
              onPressed: () => RawOcrSheet.show(
                context,
                rawText: state.rawText,
              ),
              icon: const Icon(Icons.description_outlined, size: 20),
            ),
          IconButton(
            tooltip: 'Pilih PDF lain',
            onPressed: state.isSaving ? null : _pickAnotherPdf,
            icon: const Icon(Icons.upload_file_outlined, size: 20),
          ),
        ],
      ),
      body: state.isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Memproses daftar transaksi dari PDF...'),
                ],
              ),
            )
          : CustomScrollView(
              slivers: [
                if (state.error != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _InlineBanner(
                        icon: Icons.error_outline_rounded,
                        color: AppColors.danger,
                        background: AppColors.dangerSoft,
                        message: state.error!,
                      ),
                    ),
                  ),
                if (state.summary.hasAnyMetadata ||
                    state.summary.balanceMatchesRows != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _StatementSummaryCard(summary: state.summary),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _WalletSelectorCard(
                      walletsAsync: walletsAsync,
                      selectedWalletId: state.selectedWalletId,
                      onSelectWallet: (id) {
                        setState(() => _invalidTransferItemId = null);
                        ref
                            .read(pdfImportControllerProvider.notifier)
                            .selectTargetWallet(id);
                      },
                      onCreateWallet: () => WalletFormSheet.show(context),
                    ),
                  ),
                ),
                if (state.items.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: _BulkActionBar(
                        selectedCount: state.selectedCount,
                        totalCount: state.items.length,
                        duplicateCount: state.duplicateCount,
                        onSelectAll: ref
                            .read(pdfImportControllerProvider.notifier)
                            .selectAll,
                        onDeselectAll: ref
                            .read(pdfImportControllerProvider.notifier)
                            .deselectAll,
                        onDeselectDuplicates: ref
                            .read(pdfImportControllerProvider.notifier)
                            .deselectDuplicates,
                        onAddManual: _openManualEntry,
                      ),
                    ),
                  ),
                if (state.items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.receipt_long_outlined,
                              size: 40,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Belum ada transaksi terbaca',
                              style: textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Pastikan file PDF berupa laporan mutasi digital (bukan foto scan).',
                              style: textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    sliver: SliverList.separated(
                      itemCount: state.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = state.items[index];
                        final hasBalanceMismatch =
                            state.summary.mismatchedRowIds.contains(item.id);
                        final isInvalidTransfer =
                            _invalidTransferItemId == item.id;
                        return _PdfTransactionRow(
                          item: item,
                          categoryIconKey:
                              iconKeyByCategoryId[item.categoryId] ?? 'other',
                          hasBalanceMismatch: hasBalanceMismatch,
                          isInvalidTransfer: isInvalidTransfer,
                          onToggle: () => ref
                              .read(pdfImportControllerProvider.notifier)
                              .toggleItem(item.id),
                          onTap: () => _editRow(item),
                        );
                      },
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.selectedWalletId == null && state.items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Pilih dompet tujuan dulu untuk menyimpan',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.warning,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              FilledButton(
                onPressed: state.canSave ? _saveSelected : null,
                child: state.isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text('Simpan ${state.selectedCount} transaksi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatementSummaryCard extends StatelessWidget {
  const _StatementSummaryCard({required this.summary});

  final StatementSummary summary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final matches = summary.balanceMatchesRows;

    return Container(
      padding: const EdgeInsets.all(14),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (summary.accountLabel != null)
                      Text(
                        summary.accountLabel!,
                        style: textTheme.titleSmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (summary.periodLabel != null)
                      Text(
                        'Periode: ${summary.periodLabel!}',
                        style: textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (matches != null)
                _StatusPill(
                  label: matches
                      ? 'Saldo cocok'
                      : summary.mismatchedRowIds.isNotEmpty
                          ? '${summary.mismatchedRowIds.length} selisih saldo'
                          : 'Periksa saldo',
                  color: matches ? AppColors.inflow : AppColors.warning,
                  background:
                      matches ? AppColors.inflowSoft : AppColors.warningSoft,
                  icon: matches
                      ? Icons.check_circle_outline_rounded
                      : Icons.warning_amber_rounded,
                ),
            ],
          ),
          if (summary.openingBalance != null ||
              summary.totalIncome != null ||
              summary.totalExpense != null ||
              summary.closingBalance != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                if (summary.openingBalance != null)
                  _SummaryMetric(
                    label: 'Saldo awal',
                    value: CurrencyFormatter.formatIdr(summary.openingBalance!),
                  ),
                if (summary.totalIncome != null)
                  _SummaryMetric(
                    label: 'Pemasukan',
                    value: CurrencyFormatter.formatIdr(
                      summary.totalIncome!,
                      isPositive: true,
                    ),
                    valueColor: AppColors.inflow,
                  ),
                if (summary.totalExpense != null)
                  _SummaryMetric(
                    label: 'Pengeluaran',
                    value: CurrencyFormatter.formatIdr(
                      summary.totalExpense!,
                      isNegative: true,
                    ),
                    valueColor: AppColors.danger,
                  ),
                if (summary.closingBalance != null)
                  _SummaryMetric(
                    label: 'Saldo akhir',
                    value: CurrencyFormatter.formatIdr(summary.closingBalance!),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.tabularFigures(
            textTheme.labelLarge!.copyWith(
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _WalletSelectorCard extends StatelessWidget {
  const _WalletSelectorCard({
    required this.walletsAsync,
    required this.selectedWalletId,
    required this.onSelectWallet,
    required this.onCreateWallet,
  });

  final AsyncValue<List<Wallet>> walletsAsync;
  final String? selectedWalletId;
  final ValueChanged<String> onSelectWallet;
  final VoidCallback onCreateWallet;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selectedWalletId == null
              ? AppColors.warning.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dompet tujuan',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Pilih dompet untuk mengecek duplikat dan menyimpan transaksi.',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          walletsAsync.when(
            loading: () => const SizedBox(
              height: 36,
              child: Center(child: LinearProgressIndicator()),
            ),
            error: (_, _) => Text(
              'Gagal memuat daftar dompet.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
            ),
            data: (wallets) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final wallet in wallets)
                  ChoiceChip(
                    label: Text(wallet.name),
                    selected: selectedWalletId == wallet.id,
                    onSelected: (_) => onSelectWallet(wallet.id),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Dompet baru'),
                  onPressed: onCreateWallet,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BulkActionBar extends StatelessWidget {
  const _BulkActionBar({
    required this.selectedCount,
    required this.totalCount,
    required this.duplicateCount,
    required this.onSelectAll,
    required this.onDeselectAll,
    required this.onDeselectDuplicates,
    required this.onAddManual,
  });

  final int selectedCount;
  final int totalCount;
  final int duplicateCount;
  final VoidCallback onSelectAll;
  final VoidCallback onDeselectAll;
  final VoidCallback onDeselectDuplicates;
  final VoidCallback onAddManual;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '$selectedCount dari $totalCount dipilih',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (duplicateCount > 0) ...[
              const SizedBox(width: 8),
              _StatusPill(
                label: '$duplicateCount duplikat',
                color: AppColors.warning,
                background: AppColors.warningSoft,
              ),
            ],
            const Spacer(),
            TextButton.icon(
              onPressed: onAddManual,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Tambah'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ActionChip(
              label: const Text('Pilih semua'),
              visualDensity: VisualDensity.compact,
              onPressed: onSelectAll,
            ),
            ActionChip(
              label: const Text('Kosongkan'),
              visualDensity: VisualDensity.compact,
              onPressed: onDeselectAll,
            ),
            if (duplicateCount > 0)
              ActionChip(
                label: const Text('Lewati duplikat'),
                visualDensity: VisualDensity.compact,
                onPressed: onDeselectDuplicates,
              ),
          ],
        ),
      ],
    );
  }
}

class _PdfTransactionRow extends StatelessWidget {
  const _PdfTransactionRow({
    required this.item,
    required this.categoryIconKey,
    required this.hasBalanceMismatch,
    required this.isInvalidTransfer,
    required this.onToggle,
    required this.onTap,
  });

  final ParsedTransaction item;
  final String categoryIconKey;
  final bool hasBalanceMismatch;
  final bool isInvalidTransfer;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isIncome = item.type == 'income';
    final isTransfer = item.type == 'transfer';
    final borderColor = isInvalidTransfer
        ? AppColors.danger
        : hasBalanceMismatch
            ? AppColors.warning.withValues(alpha: 0.6)
            : AppColors.border;

    final timeLabel =
        item.occurredAt.hour != 0 || item.occurredAt.minute != 0
            ? ' · ${item.occurredAt.hour.toString().padLeft(2, '0')}:${item.occurredAt.minute.toString().padLeft(2, '0')}'
            : '';

    return Opacity(
      opacity: item.selected ? 1.0 : 0.55,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: item.selected,
                  onChanged: (_) => onToggle(),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 2),
                Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: AppColors.elevated,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    isTransfer
                        ? Icons.swap_horiz_rounded
                        : isIncome
                            ? Icons.south_west_rounded
                            : CategoryIcon.resolve(categoryIconKey),
                    size: 18,
                    color: isIncome
                        ? AppColors.inflow
                        : isTransfer
                            ? AppColors.accent
                            : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${DateFormatter.shortDate(item.occurredAt)} ${item.occurredAt.year}$timeLabel',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (item.note.trim().isNotEmpty)
                            _MetaTag(label: item.note.trim()),
                          if (item.categoryName != null && !isTransfer)
                            _MetaTag(
                              label: item.categoryName!,
                              color: AppColors.accent,
                              background: AppColors.accentSoft,
                            ),
                          if (isTransfer)
                            const _MetaTag(
                              label: 'Transfer',
                              color: AppColors.accent,
                              background: AppColors.accentSoft,
                            ),
                          if (item.isDuplicate)
                            const _MetaTag(
                              label: 'Duplikat',
                              color: AppColors.warning,
                              background: AppColors.warningSoft,
                            ),
                          if (hasBalanceMismatch)
                            const _MetaTag(
                              label: 'Cek saldo',
                              color: AppColors.warning,
                              background: AppColors.warningSoft,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AmountText(
                  item.amount,
                  isPositive: isIncome,
                  isNegative: !isIncome && !isTransfer,
                  color: isIncome
                      ? AppColors.inflow
                      : isTransfer
                          ? AppColors.accent
                          : AppColors.textPrimary,
                  style: textTheme.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({
    required this.label,
    this.color = AppColors.textSecondary,
    this.background = AppColors.elevated,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontSize: 10.5,
            ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.background,
    this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _InlineBanner extends StatelessWidget {
  const _InlineBanner({
    required this.icon,
    required this.color,
    required this.background,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
