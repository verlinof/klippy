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
import '../domain/ocr_models.dart';

/// Bottom sheet for editing a parsed OCR row, including converting it between
/// `Pengeluaran`, `Pemasukan`, and `Transfer`.
class ScanRowEditSheet extends ConsumerStatefulWidget {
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
  ConsumerState<ScanRowEditSheet> createState() => _ScanRowEditSheetState();
}

class _ScanRowEditSheetState extends ConsumerState<ScanRowEditSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;

  late String _type;
  String? _toWalletId;
  String? _categoryId;
  String? _categoryName;
  late DateTime _occurredAt;

  String? _amountError;
  String? _titleError;
  String? _toWalletError;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _type = item.type;
    _toWalletId = item.toWalletId;
    _categoryId = item.categoryId;
    _categoryName = item.categoryName;
    _occurredAt = item.occurredAt;

    _amountController = TextEditingController(
      text: _formatDigitsWithDots(item.amount.toString()),
    );
    _titleController = TextEditingController(text: item.title);
    _noteController = TextEditingController(text: item.note);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onTypeChanged(String nextType) {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _titleError = null;
      _toWalletError = null;
      if (nextType == 'transfer') {
        _categoryId = null;
        _categoryName = null;
      } else {
        _categoryId = null;
        _categoryName = null;
      }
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

  void _submit() {
    final amount = CurrencyFormatter.parseIdrInput(_amountController.text);
    final rawTitle = _titleController.text.trim();
    final isTransfer = _type == 'transfer';

    String? amountError;
    String? titleError;
    String? toWalletError;

    if (amount == null || amount <= 0) {
      amountError = 'Nominal harus lebih dari Rp 0';
    }
    if (!isTransfer && rawTitle.isEmpty) {
      titleError = 'Judul atau merchant wajib diisi';
    }
    if (isTransfer) {
      if (_toWalletId == null || _toWalletId!.isEmpty) {
        toWalletError = 'Pilih dompet tujuan transfer';
      } else if (widget.sourceWalletId != null &&
          _toWalletId == widget.sourceWalletId) {
        toWalletError = 'Dompet tujuan harus berbeda dari dompet asal';
      }
    }

    if (amountError != null || titleError != null || toWalletError != null) {
      setState(() {
        _amountError = amountError;
        _titleError = titleError;
        _toWalletError = toWalletError;
      });
      return;
    }

    final resolvedTitle =
        rawTitle.isEmpty && isTransfer ? 'Transfer antar dompet' : rawTitle;
    final updated = widget.item.copyWith(
      title: resolvedTitle,
      amount: amount!,
      type: _type,
      toWalletId: isTransfer ? _toWalletId : null,
      clearToWalletId: !isTransfer,
      categoryId: isTransfer ? null : _categoryId,
      categoryName: isTransfer ? null : _categoryName,
      clearCategory: isTransfer || _categoryId == null,
      occurredAt: _occurredAt,
      note: _noteController.text.trim(),
      confidence: ConfidenceLevel.high,
    );

    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final activeWallets = ref.watch(activeWalletsProvider).asData?.value ?? const [];
    final categories = (ref.watch(categoriesProvider).asData?.value ?? const [])
        .where((c) => c.type == _type)
        .toList();

    final isTransfer = _type == 'transfer';
    final destinationWallets = activeWallets
        .where((w) => widget.sourceWalletId == null || w.id != widget.sourceWalletId)
        .toList();

    if (!isTransfer &&
        categories.isNotEmpty &&
        !categories.any((c) => c.id == _categoryId)) {
      final fallback = categories.firstWhere(
        (c) => c.name.toLowerCase() == 'lainnya',
        orElse: () => categories.first,
      );
      _categoryId = fallback.id;
      _categoryName = fallback.name;
    }

    final validToWalletId =
        destinationWallets.any((w) => w.id == _toWalletId) ? _toWalletId : null;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Edit transaksi', style: textTheme.titleLarge),
                if (widget.item.isDuplicate) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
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
                  ),
                ],
                const SizedBox(height: 14),
                _ScanTypeSelector(
                  value: _type,
                  onChanged: _onTypeChanged,
                ),
                const SizedBox(height: 16),
                Text('Nominal', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [_RupiahInputFormatter()],
                  style: AppTypography.tabularFigures(
                    textTheme.headlineSmall!.copyWith(
                      color: _type == 'income'
                          ? AppColors.inflow
                          : _type == 'transfer'
                              ? AppColors.accent
                              : AppColors.textPrimary,
                    ),
                  ),
                  onChanged: (_) {
                    if (_amountError != null) {
                      setState(() => _amountError = null);
                    }
                  },
                  decoration: InputDecoration(
                    prefixText: 'Rp ',
                    prefixStyle: AppTypography.tabularFigures(
                      textTheme.headlineSmall!.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    hintText: '0',
                    errorText: _amountError,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isTransfer ? 'Judul (opsional)' : 'Judul / merchant',
                  style: textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _titleController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_titleError != null) {
                      setState(() => _titleError = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: isTransfer
                        ? 'Transfer antar dompet'
                        : 'Nama transaksi atau merchant',
                    errorText: _titleError,
                  ),
                ),
                if (isTransfer) ...[
                  const SizedBox(height: 14),
                  Text('Ke dompet', style: textTheme.labelMedium),
                  const SizedBox(height: 6),
                  _DestinationWalletDropdown(
                    value: validToWalletId,
                    wallets: destinationWallets,
                    errorText: _toWalletError,
                    onChanged: (value) {
                      setState(() {
                        _toWalletId = value;
                        _toWalletError = null;
                      });
                    },
                  ),
                ] else ...[
                  const SizedBox(height: 14),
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
                            setState(() {
                              _categoryId = category.id;
                              _categoryName = category.name;
                            });
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: AppColors.accent,
                        ),
                        label: const Text('Kategori baru'),
                        backgroundColor: AppColors.accentSoft,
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
                            setState(() {
                              _categoryId = created.id;
                              _categoryName = created.name;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Text('Tanggal', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.elevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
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
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Catatan (opsional)', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Tambahkan keterangan singkat',
                  ),
                ),
                if (widget.item.rawLine.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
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
                      widget.item.rawLine,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _submit,
                  child: const Text('Simpan perubahan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanTypeSelector extends StatelessWidget {
  const _ScanTypeSelector({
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
        color: AppColors.elevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(item.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: value == item.key
                        ? (item.key == 'income'
                            ? AppColors.inflowSoft
                            : AppColors.accentSoft)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    border: value == item.key
                        ? Border.all(
                            color: item.key == 'income'
                                ? AppColors.inflow.withValues(alpha: 0.45)
                                : AppColors.accent.withValues(alpha: 0.45),
                          )
                        : null,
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
                              : AppColors.accent)
                          : AppColors.textSecondary,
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

class _DestinationWalletDropdown extends StatelessWidget {
  const _DestinationWalletDropdown({
    required this.value,
    required this.wallets,
    required this.onChanged,
    this.errorText,
  });

  final String? value;
  final List<Wallet> wallets;
  final ValueChanged<String?> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: AppColors.elevated,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: AppColors.textSecondary,
      ),
      decoration: InputDecoration(
        hintText: wallets.isEmpty
            ? 'Tambahkan dompet lain terlebih dahulu'
            : 'Pilih dompet tujuan',
        errorText: errorText,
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
                    wallet.name,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: wallets.isEmpty ? null : onChanged,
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
