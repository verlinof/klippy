import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/category_icon.dart';
import '../../categories/presentation/category_form_dialog.dart';
import '../../wallets/domain/wallet.dart';
import '../domain/transaction_item.dart';

/// Fast Obsidian-neutral manual entry & edit bottom sheet supporting
/// `Pengeluaran`, `Pemasukan`, and `Transfer` with a pinned bottom save action.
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
  late final TextEditingController _amountController;
  late final TextEditingController _titleController;

  late String _type;
  String? _walletId;
  String? _toWalletId;
  String? _categoryId;
  late DateTime _occurredAt;

  String? _amountError;
  String? _titleError;
  String? _walletError;
  String? _toWalletError;
  bool _isSaving = false;
  bool _didInitDefaults = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _type = existing?.type ?? 'expense';
    _walletId = existing?.walletId ?? widget.initialWalletId;
    _toWalletId = existing?.toWalletId;
    _categoryId = existing?.categoryId;
    _occurredAt = existing?.occurredAt ?? DateTime.now();

    final initialAmount = existing != null
        ? _formatDigitsWithDots(existing.amount.toString())
        : '';
    _amountController = TextEditingController(text: initialAmount);
    _titleController = TextEditingController(text: existing?.title ?? '');

    if (!_isEditing && _walletId == null) {
      _loadLastWalletId();
    }
  }

  Future<void> _loadLastWalletId() async {
    final lastId = await ref
        .read(preferencesStoreProvider)
        .getString(AppPreferenceKeys.lastWalletId);
    if (!mounted || lastId == null || _walletId != null) return;
    setState(() {
      _walletId = lastId;
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _onTypeChanged(String nextType) {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _titleError = null;
      _toWalletError = null;
      _categoryId = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Pilih tanggal transaksi',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
      );
    });
  }

  Future<void> _submit() async {
    final amount = CurrencyFormatter.parseIdrInput(_amountController.text);
    final rawTitle = _titleController.text.trim();
    final isTransfer = _type == 'transfer';

    String? amountError;
    String? titleError;
    String? walletError;
    String? toWalletError;

    if (amount == null || amount <= 0) {
      amountError = 'Nominal harus lebih dari Rp 0';
    }
    if (!isTransfer && rawTitle.isEmpty) {
      titleError = 'Judul atau merchant wajib diisi';
    }
    if (_walletId == null || _walletId!.isEmpty) {
      walletError = 'Pilih dompet terlebih dahulu';
    }
    if (isTransfer) {
      if (_toWalletId == null || _toWalletId!.isEmpty) {
        toWalletError = 'Pilih dompet tujuan';
      } else if (_toWalletId == _walletId) {
        toWalletError = 'Dompet tujuan harus berbeda dari dompet asal';
      }
    }

    if (amountError != null ||
        titleError != null ||
        walletError != null ||
        toWalletError != null) {
      setState(() {
        _amountError = amountError;
        _titleError = titleError;
        _walletError = walletError;
        _toWalletError = toWalletError;
      });
      return;
    }

    final resolvedTitle =
        rawTitle.isEmpty && isTransfer ? 'Transfer antar dompet' : rawTitle;
    final draft = TransactionDraft(
      walletId: _walletId!,
      toWalletId: isTransfer ? _toWalletId : null,
      categoryId: isTransfer ? null : _categoryId,
      type: _type,
      amount: amount!,
      title: resolvedTitle,
      note: widget.existing?.note ?? '',
      occurredAt: _occurredAt,
      source: widget.existing?.source ?? 'manual',
    );

    if (widget.returnDraftOnly) {
      Navigator.of(context).pop(draft);
      return;
    }

    setState(() {
      _isSaving = true;
      _amountError = null;
      _titleError = null;
      _walletError = null;
      _toWalletError = null;
    });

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
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Transaksi "${existing.title}" dihapus'),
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
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(allWalletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    final allWallets = walletsAsync.value ?? const [];
    final availableWallets = allWallets.where((w) {
      if (!w.isArchived) return true;
      return w.id == widget.existing?.walletId ||
          w.id == widget.existing?.toWalletId;
    }).toList();

    if (!_didInitDefaults && availableWallets.isNotEmpty) {
      _didInitDefaults = true;
      final hasCurrentWallet = availableWallets.any((w) => w.id == _walletId);
      if (!hasCurrentWallet) {
        _walletId = availableWallets.first.id;
      }
    }

    final categories = (categoriesAsync.value ?? const [])
        .where((c) => c.type == _type)
        .toList();
    if (_type != 'transfer' &&
        categories.isNotEmpty &&
        !categories.any((c) => c.id == _categoryId)) {
      final fallback = categories.firstWhere(
        (c) => c.name.toLowerCase() == 'lainnya',
        orElse: () => categories.first,
      );
      _categoryId = fallback.id;
    }

    final viewInsets = MediaQuery.viewInsetsOf(context);
    final isTransfer = _type == 'transfer';
    final amountAccent = _type == 'income'
        ? AppColors.inflow
        : _type == 'transfer'
            ? AppColors.accent
            : AppColors.textPrimary;

    InputDecoration sheetFieldDecoration({
      required String hintText,
      String? errorText,
      Widget? prefixIcon,
      String? prefixText,
      TextStyle? prefixStyle,
      EdgeInsetsGeometry? contentPadding,
    }) {
      return InputDecoration(
        filled: true,
        fillColor: AppColors.inputFill,
        hintText: hintText,
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary.withValues(alpha: 0.72),
        ),
        errorText: errorText,
        prefixIcon: prefixIcon,
        prefixText: prefixText,
        prefixStyle: prefixStyle,
        contentPadding: contentPadding ??
            const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.inputBorder,
            width: 1.2,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.inputBorder,
            width: 1.2,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.accent,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.danger,
            width: 1.2,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.danger,
            width: 1.8,
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit transaksi' : 'Input manual',
                      style: textTheme.titleLarge,
                    ),
                  ),
                  if (_isEditing && !widget.returnDraftOnly)
                    IconButton(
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
                    ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TypeSegmentedSelector(
                      value: _type,
                      onChanged: _onTypeChanged,
                    ),
                    const SizedBox(height: 18),
                    Text('Nominal', style: textTheme.labelMedium),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [_RupiahInputFormatter()],
                      autofocus: !_isEditing,
                      style: AppTypography.tabularFigures(
                        textTheme.displaySmall!.copyWith(
                          fontSize: 30,
                          letterSpacing: -0.6,
                          color: amountAccent,
                        ),
                      ),
                      onChanged: (_) {
                        if (_amountError != null) {
                          setState(() => _amountError = null);
                        }
                      },
                      decoration: sheetFieldDecoration(
                        hintText: '0',
                        errorText: _amountError,
                        prefixText: 'Rp ',
                        prefixStyle: AppTypography.tabularFigures(
                          textTheme.headlineSmall!.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isTransfer ? 'Judul (opsional)' : 'Judul / merchant',
                      style: textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _titleController,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                      decoration: sheetFieldDecoration(
                        hintText: isTransfer
                            ? 'Transfer antar dompet'
                            : 'Contoh: Kopi Kenangan, PLN, Gaji',
                        errorText: _titleError,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isTransfer ? 'Dari dompet' : 'Dompet',
                      style: textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    _WalletDropdownField(
                      value: availableWallets.any((w) => w.id == _walletId)
                          ? _walletId
                          : null,
                      hint: 'Pilih dompet',
                      wallets: availableWallets,
                      errorText: _walletError,
                      decoration: sheetFieldDecoration(
                        hintText: 'Pilih dompet',
                        errorText: _walletError,
                      ),
                      onChanged: (value) {
                        setState(() {
                          _walletId = value;
                          _walletError = null;
                          if (_toWalletError != null && value != _toWalletId) {
                            _toWalletError = null;
                          }
                        });
                      },
                    ),
                    if (isTransfer) ...[
                      const SizedBox(height: 16),
                      Text('Ke dompet', style: textTheme.labelMedium),
                      const SizedBox(height: 6),
                      _WalletDropdownField(
                        value: availableWallets.any((w) => w.id == _toWalletId)
                            ? _toWalletId
                            : null,
                        hint: 'Pilih dompet tujuan',
                        wallets: availableWallets,
                        errorText: _toWalletError,
                        decoration: sheetFieldDecoration(
                          hintText: 'Pilih dompet tujuan',
                          errorText: _toWalletError,
                        ),
                        onChanged: (value) {
                          setState(() {
                            _toWalletId = value;
                            _toWalletError = null;
                          });
                        },
                      ),
                    ],
                    if (!isTransfer) ...[
                      const SizedBox(height: 16),
                      Text('Kategori', style: textTheme.labelMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final category in categories)
                            ChoiceChip(
                              selected: category.id == _categoryId,
                              avatar: Icon(
                                CategoryIcon.resolve(category.iconKey),
                                size: 16,
                                color: category.id == _categoryId
                                    ? AppColors.accent
                                    : AppColors.textSecondary,
                              ),
                              label: Text(category.name),
                              backgroundColor: AppColors.inputFill,
                              selectedColor: AppColors.accentSoft,
                              side: BorderSide(
                                color: category.id == _categoryId
                                    ? AppColors.accent
                                    : AppColors.border,
                              ),
                              labelStyle: textTheme.labelMedium?.copyWith(
                                color: category.id == _categoryId
                                    ? AppColors.accent
                                    : AppColors.textPrimary,
                                fontWeight: category.id == _categoryId
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                              onSelected: (_) {
                                setState(() => _categoryId = category.id);
                              },
                            ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.add_outlined,
                              size: 16,
                              color: AppColors.accent,
                            ),
                            label: const Text('Kategori baru'),
                            backgroundColor: AppColors.inputFill,
                            side: BorderSide(
                              color: AppColors.accent.withValues(alpha: 0.45),
                            ),
                            labelStyle: textTheme.labelMedium?.copyWith(
                              color: AppColors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                            onPressed: () async {
                              final created = await showCategoryFormDialog(
                                context,
                                ref,
                                type: _type,
                              );
                              if (created != null && mounted) {
                                setState(() => _categoryId = created.id);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text('Tanggal', style: textTheme.labelMedium),
                    const SizedBox(height: 6),
                    Material(
                      color: AppColors.inputFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                        side: const BorderSide(
                          color: AppColors.inputBorder,
                          width: 1.2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _pickDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  DateFormatter.fullDate(_occurredAt),
                                  style: AppTypography.tabularFigures(
                                    textTheme.bodyMedium!,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.keyboard_arrow_down_outlined,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: FilledButton(
                  onPressed: _isSaving ? null : _submit,
                  child: Text(
                    _isSaving
                        ? 'Menyimpan...'
                        : widget.returnDraftOnly
                            ? 'Pakai transaksi'
                            : _isEditing
                                ? 'Simpan perubahan'
                                : 'Simpan transaksi',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeSegmentedSelector extends StatelessWidget {
  const _TypeSegmentedSelector({
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = [
      (key: 'expense', label: 'Pengeluaran'),
      (key: 'income', label: 'Pemasukan'),
      (key: 'transfer', label: 'Transfer'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: () => onChanged(item.key),
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: value == item.key
                          ? AppColors.elevated
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      item.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: value == item.key
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == item.key
                            ? (item.key == 'income'
                                ? AppColors.inflow
                                : item.key == 'transfer'
                                    ? AppColors.accent
                                    : AppColors.textPrimary)
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WalletDropdownField extends StatelessWidget {
  const _WalletDropdownField({
    required this.value,
    required this.hint,
    required this.wallets,
    required this.onChanged,
    required this.decoration,
    this.errorText,
  });

  final String? value;
  final String hint;
  final List<Wallet> wallets;
  final ValueChanged<String?> onChanged;
  final InputDecoration decoration;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: AppColors.elevated,
      icon: const Icon(
        Icons.keyboard_arrow_down_outlined,
        color: AppColors.textSecondary,
      ),
      decoration: decoration.copyWith(
        errorText: errorText,
        hintText: hint,
      ),
      items: [
        for (final wallet in wallets)
          DropdownMenuItem<String>(
            value: wallet.id,
            child: Row(
              children: [
                Icon(
                  CategoryIcon.resolve(wallet.kind),
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    wallet.isArchived
                        ? '${wallet.name} (diarsipkan)'
                        : wallet.name,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final buffer = StringBuffer();
    for (final rune in newValue.text.runes) {
      if (rune >= 48 && rune <= 57) {
        buffer.writeCharCode(rune);
      }
    }

    final digits = buffer.toString();
    if (digits.isEmpty) {
      return const TextEditingValue();
    }

    final trimmed = digits.replaceFirst(RegExp(r'^0+'), '');
    final formatted = trimmed.isEmpty ? '' : _formatDigitsWithDots(trimmed);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

String _formatDigitsWithDots(String digits) {
  final buffer = StringBuffer();
  final len = digits.length;
  for (var i = 0; i < len; i++) {
    if (i > 0 && (len - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
