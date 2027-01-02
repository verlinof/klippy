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
                            if (state.rawText.trim().isNotEmpty) ...[
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () => RawOcrSheet.show(
                                  context,
                                  rawText: state.rawText,
                                ),
                                icon: const Icon(
                                  Icons.description_outlined,
                                  size: 18,
                                ),
                                label: const Text('Lihat teks PDF'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    sliver: DecoratedSliver(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      sliver: SliverList.separated(
                        itemCount: state.items.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          indent: 62,
                          endIndent: 16,
                          color: AppColors.border,
                        ),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                    if (summary.periodLabel != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        summary.periodLabel!,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (matches != null) ...[
                const SizedBox(width: 8),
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
            ],
          ),
          if (summary.openingBalance != null ||
              summary.totalIncome != null ||
              summary.totalExpense != null ||
              summary.closingBalance != null) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 20,
              runSpacing: 10,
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dompet tujuan',
            style: textTheme.titleSmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  '$selectedCount dari $totalCount dipilih',
                  style: AppTypography.tabularFigures(
                    textTheme.titleSmall!.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (duplicateCount > 0)
                  _StatusPill(
                    label: '$duplicateCount duplikat',
                    color: AppColors.warning,
                    background: AppColors.warningSoft,
                  ),
              ],
            ),
            TextButton.icon(
              onPressed: onAddManual,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Tambah'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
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
              side: const BorderSide(color: AppColors.border),
              onPressed: onSelectAll,
            ),
            ActionChip(
              label: const Text('Kosongkan'),
              visualDensity: VisualDensity.compact,
              side: const BorderSide(color: AppColors.border),
              onPressed: onDeselectAll,
            ),
            if (duplicateCount > 0)
              ActionChip(
                label: const Text('Lewati duplikat'),
                visualDensity: VisualDensity.compact,
                side: const BorderSide(color: AppColors.border),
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

    final timeLabel =
        item.occurredAt.hour != 0 || item.occurredAt.minute != 0
            ? ' ${item.occurredAt.hour.toString().padLeft(2, '0')}:${item.occurredAt.minute.toString().padLeft(2, '0')}'
            : '';
    final dateLabel = '${DateFormatter.shortDate(item.occurredAt)}$timeLabel';

    final metaParts = <String>[
      if (isTransfer)
        'Transfer'
      else if (item.categoryName != null && item.categoryName!.trim().isNotEmpty)
        item.categoryName!.trim(),
      dateLabel,
    ];

    final badgeBg = isIncome
        ? AppColors.inflowSoft
        : isTransfer
            ? AppColors.accentSoft
            : null;
    final badgeIconColor = isIncome
        ? AppColors.inflow
        : isTransfer
            ? AppColors.accent
            : null;

    final hasExceptions =
        item.isDuplicate || hasBalanceMismatch || isInvalidTransfer;

    return Opacity(
      opacity: item.selected ? 1.0 : 0.52,
      child: ColoredBox(
        color: isInvalidTransfer
            ? AppColors.dangerSoft
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Checkbox(
                  value: item.selected,
                  onChanged: (_) => onToggle(),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 2),
                CategoryIcon.badge(
                  isTransfer ? 'transfer' : categoryIconKey,
                  size: 36,
                  iconSize: 17,
                  backgroundColor: badgeBg,
                  iconColor: badgeIconColor,
                ),
                const SizedBox(width: 12),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metaParts.join(' · '),
                        style: AppTypography.tabularFigures(
                          textTheme.bodySmall!.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasExceptions) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (isInvalidTransfer)
                              const _MetaTag(
                                label: 'Pilih dompet tujuan',
                                color: AppColors.danger,
                                background: AppColors.dangerSoft,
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
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AmountText(
                  item.amount,
                  isPositive: isIncome,
                  isNegative: !isIncome && !isTransfer,
                  color: isIncome
                      ? AppColors.inflow
                      : isTransfer
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                  style: textTheme.labelLarge,
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'Edit transaksi',
                  onPressed: onTap,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  padding: const EdgeInsets.all(6),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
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
