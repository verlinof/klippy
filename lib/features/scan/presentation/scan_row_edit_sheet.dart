import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../transactions/presentation/widgets/transaction_form_sheet.dart';
import '../domain/ocr_models.dart';

/// Bottom sheet for editing a parsed OCR/PDF row backed by the shared
/// [TransactionFormSheet] so every input matches `ManualEntrySheet`.
class ScanRowEditSheet extends StatelessWidget {
  const ScanRowEditSheet({
    super.key,
    required this.item,
    this.sourceWalletId,
  });

  final ParsedTransaction item;
  final String? sourceWalletId;

  static Future<ParsedTransaction?> show(
    BuildContext context, {
    required ParsedTransaction item,
    String? sourceWalletId,
  }) {
    return showModalBottomSheet<ParsedTransaction>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ScanRowEditSheet(
        item: item,
        sourceWalletId: sourceWalletId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return TransactionFormSheet(
      sheetTitle: 'Edit transaksi',
      submitLabel: 'Simpan perubahan',
      initialType: item.type,
      initialAmount: item.amount,
      initialTitle: item.title,
      initialToWalletId: item.toWalletId,
      initialCategoryId: item.categoryId,
      initialCategoryName: item.categoryName,
      initialOccurredAt: item.occurredAt,
      showSourceWalletField: false,
      fixedSourceWalletId: sourceWalletId,
      topBanner: item.isDuplicate
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mungkin sudah tercatat di dompet yang dipilih.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : null,
      extraBottomContent: item.rawLine.trim().isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Baris asli OCR', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    item.rawLine,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            )
          : null,
      onSubmit: (value) async {
        final isTransfer = value.type == 'transfer';
        final updated = item.copyWith(
          title: value.title,
          amount: value.amount,
          type: value.type,
          toWalletId: isTransfer ? value.toWalletId : null,
          clearToWalletId: !isTransfer,
          categoryId: isTransfer ? null : value.categoryId,
          categoryName: isTransfer ? null : value.categoryName,
          clearCategory: isTransfer || value.categoryId == null,
          occurredAt: value.occurredAt,
          note: item.note,
          confidence: ConfidenceLevel.high,
        );
        Navigator.of(context).pop(updated);
      },
    );
  }
}
