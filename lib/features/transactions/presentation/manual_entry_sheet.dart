import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/transaction_item.dart';
import 'widgets/transaction_form_sheet.dart';

/// Manual entry & edit bottom sheet backed by the shared [TransactionFormSheet].
class ManualEntrySheet extends ConsumerStatefulWidget {
  const ManualEntrySheet({
    super.key,
    this.existing,
    this.initialWalletId,
    this.returnDraftOnly = false,
  });

  final TransactionItem? existing;
  final String? initialWalletId;
  final bool returnDraftOnly;

  static Future<TransactionDraft?> show(
    BuildContext context, {
    TransactionItem? existing,
    String? initialWalletId,
    bool returnDraftOnly = false,
  }) {
    return showModalBottomSheet<TransactionDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ManualEntrySheet(
        existing: existing,
        initialWalletId: initialWalletId,
        returnDraftOnly: returnDraftOnly,
      ),
    );
  }

  @override
  ConsumerState<ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends ConsumerState<ManualEntrySheet> {
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  Future<void> _submit(TransactionFormValue value) async {
    final isTransfer = value.type == 'transfer';
    final draft = TransactionDraft(
      walletId: value.walletId,
      toWalletId: isTransfer ? value.toWalletId : null,
      categoryId: isTransfer ? null : value.categoryId,
      type: value.type,
      amount: value.amount,
      title: value.title,
      note: widget.existing?.note ?? '',
      occurredAt: value.occurredAt,
      source: widget.existing?.source ?? 'manual',
    );

    if (widget.returnDraftOnly) {
      Navigator.of(context).pop(draft);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(transactionRepositoryProvider);
      if (_isEditing) {
        final existing = widget.existing!;
        await repo.updateTransaction(
          existing.copyWith(
            walletId: draft.walletId,
            toWalletId: draft.toWalletId,
            clearToWalletId: !isTransfer,
            categoryId: draft.categoryId,
            clearCategoryId: isTransfer || draft.categoryId == null,
            type: draft.type,
            amount: draft.amount,
            title: draft.title,
            note: draft.note,
            occurredAt: draft.occurredAt,
            updatedAt: DateTime.now(),
          ),
        );
      } else {
        await repo.createTransaction(draft);
      }

      await ref
          .read(preferencesStoreProvider)
          .setString(AppPreferenceKeys.lastWalletId, draft.walletId);
      refreshAllData(ref);

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(draft);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _isEditing ? 'Transaksi diperbarui' : 'Transaksi disimpan',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _deleteExisting() async {
    final existing = widget.existing;
    if (existing == null) return;

    final repo = ref.read(transactionRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.deleteTransaction(existing.id);
    refreshAllData(ref);

    if (!mounted) return;
    Navigator.of(context).pop();
    messenger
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
            onPressed: () async {
              await repo.restoreTransaction(existing);
              refreshAllData(ref);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final archivedIds = <String>{
      if (existing != null) existing.walletId,
      if (existing?.toWalletId != null) existing!.toWalletId!,
    };

    return TransactionFormSheet(
      sheetTitle: _isEditing ? 'Edit transaksi' : 'Input manual',
      submitLabel: widget.returnDraftOnly
          ? 'Pakai transaksi'
          : _isEditing
              ? 'Simpan perubahan'
              : 'Simpan transaksi',
      initialType: existing?.type ?? 'expense',
      initialAmount: existing?.amount,
      initialTitle: existing?.title ?? '',
      initialWalletId: existing?.walletId ?? widget.initialWalletId,
      initialToWalletId: existing?.toWalletId,
      initialCategoryId: existing?.categoryId,
      initialOccurredAt: existing?.occurredAt,
      includeArchivedWalletIds: archivedIds,
      loadLastWalletIfEmpty: !_isEditing && widget.initialWalletId == null,
      autofocusAmount: !_isEditing,
      isSaving: _isSaving,
      headerTrailing: _isEditing && !widget.returnDraftOnly
          ? IconButton(
              tooltip: 'Hapus transaksi',
              onPressed: _isSaving ? null : _deleteExisting,
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
              ),
              icon: const Icon(
                Icons.delete_outline,
                color: AppColors.danger,
                size: 21,
              ),
            )
          : null,
      onSubmit: _submit,
    );
  }
}
