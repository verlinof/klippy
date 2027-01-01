import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../../transactions/presentation/manual_entry_sheet.dart';
import '../../wallets/domain/wallet.dart';
import '../../wallets/presentation/wallet_form_sheet.dart';
import '../data/mlkit_ocr_service.dart';
import '../domain/ocr_models.dart';
import 'raw_ocr_sheet.dart';
import 'scan_controller.dart';
import 'scan_flow.dart';
import 'scan_row_edit_sheet.dart';

/// Review screen for confirming, editing, and batch-saving OCR-parsed
/// mutation transactions into a wallet explicitly chosen by the user.
class ScanReviewScreen extends ConsumerStatefulWidget {
  const ScanReviewScreen({
    super.key,
    this.imageFile,
    this.initialOcrResult,
    this.referenceDate,
    this.onPickAnotherImage,
  });

  final File? imageFile;
  final OcrImageResult? initialOcrResult;
  final DateTime? referenceDate;
  final Future<OcrImageResult?> Function(BuildContext context)?
      onPickAnotherImage;

  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  String? _invalidTransferItemId;

  @override
  void initState() {
    super.initState();
    final initialResult = widget.initialOcrResult;
    final imageFile = widget.imageFile;
    if (initialResult != null || imageFile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final controller = ref.read(scanControllerProvider.notifier);
        if (initialResult != null) {
          controller.loadFromOcrResult(
            initialResult,
            imagePath: imageFile?.path,
            referenceDate: widget.referenceDate,
          );
        } else if (imageFile != null) {
          controller.scanImage(
            imageFile,
            referenceDate: widget.referenceDate,
          );
        }
      });
    }
  }

  Future<void> _pickAnotherImage() async {
    final override = widget.onPickAnotherImage;
    if (override != null) {
      final result = await override(context);
      if (result == null || !mounted) return;
      setState(() => _invalidTransferItemId = null);
      await ref.read(scanControllerProvider.notifier).loadFromOcrResult(
            result,
            referenceDate: widget.referenceDate,
          );
      return;
    }

    final file = await ScanFlow.showSourcePickerAndPick(
      context,
      pickerService: ref.read(imagePickerServiceProvider),
    );
    if (file == null || !mounted) return;
    setState(() => _invalidTransferItemId = null);
    await ref.read(scanControllerProvider.notifier).scanImage(
          file,
          referenceDate: widget.referenceDate,
        );
  }

  Future<void> _pickBatchDate() async {
    final current = ref.read(scanControllerProvider).batchDate ??
        widget.referenceDate ??
        DateTime.now();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Pilih tanggal untuk semua transaksi',
      cancelText: 'Batal',
      confirmText: 'Terapkan',
    );
    if (picked == null || !mounted) return;
    await ref.read(scanControllerProvider.notifier).applyDateToAll(picked);
  }

  Future<void> _applyYesterdayToAll() async {
    final now = widget.referenceDate ?? DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 1));
    await ref.read(scanControllerProvider.notifier).applyDateToAll(yesterday);
  }

  Future<void> _openManualEntry() async {
    final currentWalletId = ref.read(scanControllerProvider).selectedWalletId;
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

    ref.read(scanControllerProvider.notifier).addManualDraft(
          draft,
          categoryName: categoryName,
        );
  }

  Future<void> _openWalletPicker(List<Wallet> activeWallets) async {
    final selectedId = ref.read(scanControllerProvider).selectedWalletId;
    final pickedWalletId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TargetWalletPickerSheet(
        wallets: activeWallets,
        selectedWalletId: selectedId,
      ),
    );

    if (pickedWalletId == null || !mounted) return;
    setState(() => _invalidTransferItemId = null);
    await ref
        .read(scanControllerProvider.notifier)
        .selectTargetWallet(pickedWalletId);
  }

  void _removeItem(ParsedTransaction item) {
    final removed =
        ref.read(scanControllerProvider.notifier).removeItem(item.id);
    if (removed == null || !mounted) return;
    if (_invalidTransferItemId == item.id) {
      setState(() => _invalidTransferItemId = null);
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          persist: false,
          content: const Text(
            'Transaksi dihapus',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'Urungkan',
            onPressed: () {
              ref.read(scanControllerProvider.notifier).restoreItem(
                    removed.item,
                    index: removed.index,
                  );
            },
          ),
        ),
      );
  }

  Future<void> _editItem(ParsedTransaction item) async {
    final sourceWalletId = ref.read(scanControllerProvider).selectedWalletId;
    final updated = await ScanRowEditSheet.show(
      context,
      item: item,
      sourceWalletId: sourceWalletId,
    );
    if (updated == null || !mounted) return;

    if (_invalidTransferItemId == updated.id) {
      setState(() => _invalidTransferItemId = null);
    }
    ref.read(scanControllerProvider.notifier).updateItem(updated);
  }

  Future<void> _saveSelected(List<Wallet> wallets) async {
    final state = ref.read(scanControllerProvider);
    final result = await ref.read(scanControllerProvider.notifier).saveSelected();
    if (!mounted) return;

    if (!result.success) {
      setState(() => _invalidTransferItemId = result.invalidTransferItemId);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ?? 'Gagal menyimpan transaksi',
            ),
          ),
        );
      return;
    }

    final walletName = wallets
            .where((w) => w.id == state.selectedWalletId)
            .map((w) => w.name)
            .firstOrNull ??
        'dompet';

    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(result.savedCount);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${result.savedCount} transaksi disimpan ke $walletName',
          ),
        ),
      );
  }

  void _openImagePreview(String imagePath) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                child: Image.file(
                  File(imagePath),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surface.withValues(alpha: 0.85),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scanControllerProvider);
    final activeWallets =
        ref.watch(activeWalletsProvider).asData?.value ?? const [];
    final allWallets = ref.watch(allWalletsProvider).asData?.value ?? const [];

    final walletNameById = <String, String>{
      for (final wallet in allWallets) wallet.id: wallet.name,
    };

    Wallet? selectedWallet;
    if (state.selectedWalletId != null) {
      for (final wallet in activeWallets) {
        if (wallet.id == state.selectedWalletId) {
          selectedWallet = wallet;
          break;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Periksa hasil scan'),
        actions: [
          IconButton(
            tooltip: 'Teks OCR',
            onPressed: () => RawOcrSheet.show(context, rawText: state.rawText),
            icon: const Icon(Icons.article_outlined),
          ),
          IconButton(
            tooltip: 'Input manual',
            onPressed: _openManualEntry,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: state.isLoading
          ? const _LoadingView()
          : _buildBody(
              state: state,
              activeWallets: activeWallets,
              selectedWallet: selectedWallet,
              walletNameById: walletNameById,
            ),
      bottomNavigationBar: state.isLoading
          ? null
          : _StickySaveBar(
              state: state,
              onSave: () => _saveSelected(activeWallets),
            ),
    );
  }

  Widget _buildBody({
    required ScanState state,
    required List<Wallet> activeWallets,
    required Wallet? selectedWallet,
    required Map<String, String> walletNameById,
  }) {
    if (state.items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _SummaryStrip(
            imagePath: state.imagePath,
            itemCount: 0,
            duplicateCount: 0,
            skippedFailedCount: state.skippedFailedCount,
            onTapImage: state.imagePath != null
                ? () => _openImagePreview(state.imagePath!)
                : null,
          ),
          const SizedBox(height: 16),
          EmptyState(
            icon: state.error != null
                ? Icons.error_outline_rounded
                : Icons.document_scanner_outlined,
            title: state.error != null
                ? 'Gambar belum terbaca'
                : 'Tidak ada transaksi terbaca',
            description: state.error ??
                'Pastikan screenshot menampilkan judul dan nominal secara jelas. Kamu bisa cek teks OCR, pilih gambar lain, atau input manual.',
            primaryLabel: 'Pilih gambar lain',
            primaryIcon: Icons.photo_library_outlined,
            onPrimaryTap: _pickAnotherImage,
            secondaryLabel: 'Input manual',
            secondaryIcon: Icons.edit_outlined,
            onSecondaryTap: _openManualEntry,
          ),
          Center(
            child: TextButton.icon(
              onPressed: () =>
                  RawOcrSheet.show(context, rawText: state.rawText),
              icon: const Icon(Icons.article_outlined, size: 18),
              label: const Text('Lihat teks OCR'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _SummaryStrip(
          imagePath: state.imagePath,
          itemCount: state.items.length,
          duplicateCount: state.duplicateCount,
          skippedFailedCount: state.skippedFailedCount,
          onTapImage: state.imagePath != null
              ? () => _openImagePreview(state.imagePath!)
              : null,
        ),
        const SizedBox(height: 12),
        _TargetWalletSelectorCard(
          selectedWallet: selectedWallet,
          onTap: () => _openWalletPicker(activeWallets),
        ),
        const SizedBox(height: 10),
        _BatchDateCard(
          batchDate: state.batchDate,
          onPickDate: _pickBatchDate,
          onApplyYesterday: _applyYesterdayToAll,
          onClear: () =>
              ref.read(scanControllerProvider.notifier).clearBatchDate(),
        ),
        if (state.error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: AppColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.error!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Daftar transaksi',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (state.duplicateCount > 0) ...[
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.warning,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => ref
                      .read(scanControllerProvider.notifier)
                      .removeDuplicates(),
                  child: const Text('Hapus duplikat'),
                ),
                const SizedBox(width: 4),
              ],
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _pickAnotherImage,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Ganti gambar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < state.items.length; i++) ...[
                _ParsedTransactionRow(
                  item: state.items[i],
                  selectedWalletId: state.selectedWalletId,
                  toWalletName: state.items[i].toWalletId != null
                      ? walletNameById[state.items[i].toWalletId!]
                      : null,
                  isInvalidTransfer:
                      _invalidTransferItemId == state.items[i].id,
                  onDelete: () => _removeItem(state.items[i]),
                  onTap: () => _editItem(state.items[i]),
                ),
                if (i < state.items.length - 1)
                  const Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color: AppColors.border,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Membaca transaksi dari gambar...',
              style: textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Diproses lokal di perangkat',
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.imagePath,
    required this.itemCount,
    required this.duplicateCount,
    required this.skippedFailedCount,
    this.onTapImage,
  });

  final String? imagePath;
  final int itemCount;
  final int duplicateCount;
  final int skippedFailedCount;
  final VoidCallback? onTapImage;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subParts = <Widget>[];

    if (duplicateCount > 0) {
      subParts.add(
        Text(
          '$duplicateCount mungkin duplikat',
          style: AppTypography.tabularFigures(
            textTheme.bodySmall!.copyWith(color: AppColors.warning),
          ),
        ),
      );
    }
    if (skippedFailedCount > 0) {
      if (subParts.isNotEmpty) {
        subParts.add(
          Text('•', style: textTheme.bodySmall),
        );
      }
      subParts.add(
        Text(
          '$skippedFailedCount gagal dilewati',
          style: AppTypography.tabularFigures(textTheme.bodySmall!),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          if (imagePath != null) ...[
            GestureDetector(
              onTap: onTapImage,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.elevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.file(
                  File(imagePath!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.image_outlined,
                    size: 22,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ] else ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.document_scanner_outlined,
                size: 20,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$itemCount transaksi terbaca',
                  style: AppTypography.tabularFigures(textTheme.titleMedium!),
                ),
                if (subParts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: subParts,
                  ),
                ],
              ],
            ),
          ),
          if (imagePath != null)
            IconButton(
              tooltip: 'Perbesar gambar',
              onPressed: onTapImage,
              icon: const Icon(
                Icons.zoom_in_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}

class _BatchDateCard extends StatelessWidget {
  const _BatchDateCard({
    required this.batchDate,
    required this.onPickDate,
    required this.onApplyYesterday,
    required this.onClear,
  });

  final DateTime? batchDate;
  final VoidCallback onPickDate;
  final VoidCallback onApplyYesterday;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasBatchDate = batchDate != null;

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: hasBatchDate
              ? AppColors.accent.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPickDate,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color:
                      hasBatchDate ? AppColors.accentSoft : AppColors.elevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.calendar_today_outlined,
                  size: 17,
                  color: hasBatchDate
                      ? AppColors.accent
                      : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tanggal transaksi',
                      style: textTheme.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasBatchDate
                          ? 'Semua: ${DateFormatter.shortDate(batchDate!)}'
                          : 'Edit per item',
                      style: AppTypography.tabularFigures(
                        textTheme.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w500,
                          color: hasBatchDate
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasBatchDate)
                IconButton(
                  tooltip: 'Kembali ke mode per item',
                  onPressed: onClear,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                )
              else
                ActionChip(
                  label: const Text('Kemarin'),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  onPressed: onApplyYesterday,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetWalletSelectorCard extends StatelessWidget {
  const _TargetWalletSelectorCard({
    required this.selectedWallet,
    required this.onTap,
  });

  final Wallet? selectedWallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasSelection = selectedWallet != null;

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: hasSelection
            ? BorderSide.none
            : BorderSide(
                color: AppColors.warning.withValues(alpha: 0.5),
              ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: hasSelection
                      ? AppColors.accentSoft
                      : AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasSelection
                      ? CategoryIcon.resolve(selectedWallet!.kind)
                      : Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: hasSelection ? AppColors.accent : AppColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dompet tujuan',
                      style: textTheme.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasSelection
                          ? selectedWallet!.name
                          : 'Pilih dompet tujuan',
                      style: textTheme.titleMedium?.copyWith(
                        color: hasSelection
                            ? AppColors.textPrimary
                            : AppColors.warning,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    hasSelection
                        ? Row(
                            children: [
                              Text(
                                '${_walletKindLabel(selectedWallet!.kind)} • ',
                                style: textTheme.bodySmall,
                              ),
                              Flexible(
                                child: AmountText(
                                  selectedWallet!.balance,
                                  style: textTheme.bodySmall,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            'Wajib dipilih untuk cek duplikat & simpan',
                            style: textTheme.bodySmall,
                          ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.textSecondary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetWalletPickerSheet extends StatelessWidget {
  const _TargetWalletPickerSheet({
    required this.wallets,
    required this.selectedWalletId,
  });

  final List<Wallet> wallets;
  final String? selectedWalletId;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pilih dompet tujuan', style: textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Pilih dompet yang sesuai dengan screenshot mutasi ini. Pengecekan duplikat disesuaikan dengan dompet terpilih.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              if (wallets.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'Belum ada dompet aktif. Tambahkan dompet terlebih dahulu.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.elevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: wallets.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        indent: 64,
                        color: AppColors.border,
                      ),
                      itemBuilder: (_, index) {
                        final wallet = wallets[index];
                        final isSelected = wallet.id == selectedWalletId;

                        return InkWell(
                          onTap: () => Navigator.of(context).pop(wallet.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                CategoryIcon.badge(
                                  wallet.kind,
                                  size: 38,
                                  iconSize: 19,
                                  backgroundColor: isSelected
                                      ? AppColors.accentSoft
                                      : AppColors.surface,
                                  iconColor: isSelected
                                      ? AppColors.accent
                                      : AppColors.textPrimary,
                                  borderColor: isSelected
                                      ? AppColors.accent.withValues(alpha: 0.4)
                                      : AppColors.border,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        wallet.name,
                                        style: textTheme.titleMedium?.copyWith(
                                          color: isSelected
                                              ? AppColors.accent
                                              : AppColors.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _walletKindLabel(wallet.kind),
                                        style: textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                AmountText(
                                  wallet.balance,
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 20,
                                  color: isSelected
                                      ? AppColors.accent
                                      : AppColors.border,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  WalletFormSheet.show(navigator.context);
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah dompet baru'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParsedTransactionRow extends StatelessWidget {
  const _ParsedTransactionRow({
    required this.item,
    required this.selectedWalletId,
    required this.toWalletName,
    required this.isInvalidTransfer,
    required this.onDelete,
    required this.onTap,
  });

  final ParsedTransaction item;
  final String? selectedWalletId;
  final String? toWalletName;
  final bool isInvalidTransfer;
  final VoidCallback onDelete;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isIncome = item.type == 'income';
    final isTransfer = item.type == 'transfer';
    final transferMissingTarget = isTransfer &&
        (item.toWalletId == null ||
            item.toWalletId!.isEmpty ||
            (selectedWalletId != null && item.toWalletId == selectedWalletId));

    final amountColor = isTransfer
        ? AppColors.accent
        : isIncome
            ? AppColors.inflow
            : AppColors.textPrimary;

    final metaParts = <String>[
      DateFormatter.shortDate(item.occurredAt),
      if (isTransfer && !transferMissingTarget)
        'Transfer → ${toWalletName ?? 'Dompet'}'
      else if (!isTransfer &&
          item.categoryName != null &&
          item.categoryName!.isNotEmpty)
        item.categoryName!,
    ];

    final hasExceptionTag = (isTransfer && transferMissingTarget) ||
        item.isDuplicate ||
        item.confidence == ConfidenceLevel.low;

    return ColoredBox(
      color: isInvalidTransfer
          ? AppColors.dangerSoft.withValues(alpha: 0.45)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.tabularFigures(
                        textTheme.bodySmall!.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (hasExceptionTag) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (isTransfer && transferMissingTarget)
                            const _StatusTag(
                              label: 'Pilih tujuan transfer',
                              backgroundColor: AppColors.dangerSoft,
                              textColor: AppColors.danger,
                            ),
                          if (item.isDuplicate)
                            const _StatusTag(
                              label: 'Duplikat',
                              backgroundColor: AppColors.warningSoft,
                              textColor: AppColors.warning,
                            ),
                          if (item.confidence == ConfidenceLevel.low)
                            const _StatusTag(
                              label: 'Perlu dicek',
                              backgroundColor: AppColors.elevated,
                              textColor: AppColors.warning,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AmountText(
                item.amount,
                showSign: isIncome,
                isPositive: isIncome,
                isNegative: !isIncome && !isTransfer,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                color: amountColor,
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'Edit transaksi',
                onPressed: onTap,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 34,
                ),
                padding: const EdgeInsets.all(5),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Hapus transaksi',
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 34,
                ),
                padding: const EdgeInsets.all(5),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: textColor,
        ),
      ),
    );
  }
}

class _StickySaveBar extends StatelessWidget {
  const _StickySaveBar({
    required this.state,
    required this.onSave,
  });

  final ScanState state;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final needsWallet =
        state.selectedWalletId == null && state.items.isNotEmpty;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (needsWallet) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Pilih dompet tujuan dulu untuk menyimpan',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: state.canSave ? onSave : null,
                child: Text(
                  state.isSaving
                      ? 'Menyimpan...'
                      : 'Simpan ${state.selectedCount} transaksi',
                  style: const TextStyle(
                    fontFeatures: AppTypography.tabularFeatureList,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _walletKindLabel(String kind) {
  return switch (kind) {
    'bank' => 'Bank',
    'ewallet' => 'E-Wallet',
    'cash' => 'Tunai',
    _ => 'Lainnya',
  };
}
