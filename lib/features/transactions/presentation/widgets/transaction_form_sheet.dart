import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/category_icon.dart';
import '../../../categories/presentation/category_form_dialog.dart';
import '../../../wallets/domain/wallet.dart';

/// Validated value emitted by [TransactionFormSheet] when the user submits.
final class TransactionFormValue {
  const TransactionFormValue({
    required this.type,
    required this.amount,
    required this.title,
    required this.walletId,
    this.toWalletId,
    this.categoryId,
    this.categoryName,
    required this.occurredAt,
  });

  final String type;
  final int amount;
  final String title;
  final String walletId;
  final String? toWalletId;
  final String? categoryId;
  final String? categoryName;
  final DateTime occurredAt;
}

/// Shared Notion Dark bottom-sheet transaction form used identically by
/// `ManualEntrySheet`, `ScanRowEditSheet` (OCR), and PDF statement editing.
///
/// Every text input, dropdown, and date field uses the exact same height,
/// padding, border radius (`AppTheme.controlRadius`), and text scale so
/// `Nominal`, `Judul`, `Dompet`, and `Tanggal` stay visually uniform.
class TransactionFormSheet extends ConsumerStatefulWidget {
  const TransactionFormSheet({
    super.key,
    required this.sheetTitle,
    required this.submitLabel,
    required this.onSubmit,
    this.initialType = 'expense',
    this.initialAmount,
    this.initialTitle = '',
    this.initialWalletId,
    this.initialToWalletId,
    this.initialCategoryId,
    this.initialCategoryName,
    this.initialOccurredAt,
    this.showSourceWalletField = true,
    this.fixedSourceWalletId,
    this.includeArchivedWalletIds = const {},
    this.loadLastWalletIfEmpty = false,
    this.autofocusAmount = false,
    this.isSaving = false,
    this.headerTrailing,
    this.topBanner,
    this.extraBottomContent,
  });

  final String sheetTitle;
  final String submitLabel;
  final Future<void> Function(TransactionFormValue value) onSubmit;

  final String initialType;
  final int? initialAmount;
  final String initialTitle;
  final String? initialWalletId;
  final String? initialToWalletId;
  final String? initialCategoryId;
  final String? initialCategoryName;
  final DateTime? initialOccurredAt;

  /// When `true`, displays the `Dompet` / `Dari dompet` dropdown.
  /// When `false` (OCR/PDF review row editing), uses [fixedSourceWalletId] for
  /// transfer validation and displays only `Ke dompet` for transfers.
  final bool showSourceWalletField;
  final String? fixedSourceWalletId;
  final Set<String> includeArchivedWalletIds;
  final bool loadLastWalletIfEmpty;
  final bool autofocusAmount;
  final bool isSaving;

  final Widget? headerTrailing;
  final Widget? topBanner;
  final Widget? extraBottomContent;

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  static const TextStyle _fieldTextStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: AppColors.textPrimary,
  );
  static const EdgeInsets _fieldPadding = EdgeInsets.symmetric(
    horizontal: 15,
    vertical: 14,
  );

  late final TextEditingController _amountController;
  late final TextEditingController _titleController;

  late String _type;
  String? _walletId;
  String? _toWalletId;
  String? _categoryId;
  String? _categoryName;
  late DateTime _occurredAt;

  String? _amountError;
  String? _titleError;
  String? _walletError;
  String? _toWalletError;
  bool _didInitDefaults = false;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _walletId = widget.showSourceWalletField
        ? widget.initialWalletId
        : widget.fixedSourceWalletId;
    _toWalletId = widget.initialToWalletId;
    _categoryId = widget.initialCategoryId;
    _categoryName = widget.initialCategoryName;
    _occurredAt = widget.initialOccurredAt ?? DateTime.now();

    final initialAmount = widget.initialAmount != null &&
            widget.initialAmount! > 0
        ? formatRupiahDigits(widget.initialAmount.toString())
        : '';
    _amountController = TextEditingController(text: initialAmount);
    _titleController = TextEditingController(text: widget.initialTitle);

    if (widget.loadLastWalletIfEmpty &&
        widget.showSourceWalletField &&
        _walletId == null) {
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
      _categoryName = null;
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

  Future<void> _handleSubmit() async {
    final amount = CurrencyFormatter.parseIdrInput(_amountController.text);
    final rawTitle = _titleController.text.trim();
    final isTransfer = _type == 'transfer';
    final effectiveSourceWalletId = widget.showSourceWalletField
        ? _walletId
        : widget.fixedSourceWalletId;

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
    if (widget.showSourceWalletField &&
        (effectiveSourceWalletId == null || effectiveSourceWalletId.isEmpty)) {
      walletError = 'Pilih dompet terlebih dahulu';
    }
    if (isTransfer) {
      if (_toWalletId == null || _toWalletId!.isEmpty) {
        toWalletError = 'Pilih dompet tujuan transfer';
      } else if (effectiveSourceWalletId != null &&
          _toWalletId == effectiveSourceWalletId) {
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

    setState(() {
      _amountError = null;
      _titleError = null;
      _walletError = null;
      _toWalletError = null;
    });

    final resolvedTitle =
        rawTitle.isEmpty && isTransfer ? 'Transfer antar dompet' : rawTitle;

    await widget.onSubmit(
      TransactionFormValue(
        type: _type,
        amount: amount!,
        title: resolvedTitle,
        walletId: effectiveSourceWalletId ?? '',
        toWalletId: isTransfer ? _toWalletId : null,
        categoryId: isTransfer ? null : _categoryId,
        categoryName: isTransfer ? null : _categoryName,
        occurredAt: _occurredAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(allWalletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    final allWallets = walletsAsync.value ?? const <Wallet>[];
    final availableWallets = allWallets.where((w) {
      if (!w.isArchived) return true;
      return widget.includeArchivedWalletIds.contains(w.id);
    }).toList();

    if (widget.showSourceWalletField &&
        !_didInitDefaults &&
        availableWallets.isNotEmpty) {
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
      _categoryName = fallback.name;
    }

    final isTransfer = _type == 'transfer';
    final effectiveSourceWalletId = widget.showSourceWalletField
        ? _walletId
        : widget.fixedSourceWalletId;
    final destinationWallets = widget.showSourceWalletField
        ? availableWallets
        : availableWallets
            .where((w) =>
                !w.isArchived &&
                (effectiveSourceWalletId == null ||
                    w.id != effectiveSourceWalletId))
            .toList();

    final amountColor = _type == 'income'
        ? AppColors.inflow
        : _type == 'transfer'
            ? AppColors.accent
            : AppColors.textPrimary;

    final viewInsets = MediaQuery.viewInsetsOf(context);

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
                    child: Text(widget.sheetTitle, style: textTheme.titleLarge),
                  ),
                  if (widget.headerTrailing != null) widget.headerTrailing!,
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
                    if (widget.topBanner != null) ...[
                      widget.topBanner!,
                      const SizedBox(height: 14),
                    ],
                    _TransactionTypeSelector(
                      value: _type,
                      onChanged: _onTypeChanged,
                    ),
                    const SizedBox(height: 18),
                    const _FieldLabel('Nominal'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [RupiahInputFormatter()],
                      autofocus: widget.autofocusAmount,
                      style: AppTypography.tabularFigures(
                        _fieldTextStyle.copyWith(color: amountColor),
                      ),
                      onChanged: (_) {
                        if (_amountError != null) {
                          setState(() => _amountError = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: '0',
                        hintStyle: AppTypography.tabularFigures(
                          _fieldTextStyle.copyWith(
                            color:
                                AppColors.textSecondary.withValues(alpha: 0.72),
                          ),
                        ),
                        prefixText: 'Rp ',
                        prefixStyle: AppTypography.tabularFigures(
                          _fieldTextStyle.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        contentPadding: _fieldPadding,
                        errorText: _amountError,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _FieldLabel(
                      isTransfer ? 'Judul (opsional)' : 'Judul / merchant',
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _titleController,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      style: _fieldTextStyle,
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: isTransfer
                            ? 'Transfer antar dompet'
                            : 'Contoh: Kopi Kenangan, PLN, Gaji',
                        hintStyle: _fieldTextStyle.copyWith(
                          fontWeight: FontWeight.w400,
                          color:
                              AppColors.textSecondary.withValues(alpha: 0.72),
                        ),
                        contentPadding: _fieldPadding,
                        errorText: _titleError,
                      ),
                    ),
                    if (widget.showSourceWalletField) ...[
                      const SizedBox(height: 16),
                      _FieldLabel(isTransfer ? 'Dari dompet' : 'Dompet'),
                      const SizedBox(height: 6),
                      _WalletDropdownField(
                        value: availableWallets.any((w) => w.id == _walletId)
                            ? _walletId
                            : null,
                        hint: 'Pilih dompet',
                        wallets: availableWallets,
                        textStyle: _fieldTextStyle,
                        contentPadding: _fieldPadding,
                        errorText: _walletError,
                        onChanged: (value) {
                          setState(() {
                            _walletId = value;
                            _walletError = null;
                            if (_toWalletError != null &&
                                value != _toWalletId) {
                              _toWalletError = null;
                            }
                          });
                        },
                      ),
                    ],
                    if (isTransfer) ...[
                      const SizedBox(height: 16),
                      const _FieldLabel('Ke dompet'),
                      const SizedBox(height: 6),
                      _WalletDropdownField(
                        value: destinationWallets.any((w) => w.id == _toWalletId)
                            ? _toWalletId
                            : null,
                        hint: destinationWallets.isEmpty
                            ? 'Tambahkan dompet lain terlebih dahulu'
                            : 'Pilih dompet tujuan',
                        wallets: destinationWallets,
                        textStyle: _fieldTextStyle,
                        contentPadding: _fieldPadding,
                        errorText: _toWalletError,
                        onChanged: destinationWallets.isEmpty
                            ? null
                            : (value) {
                                setState(() {
                                  _toWalletId = value;
                                  _toWalletError = null;
                                });
                              },
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                      const _FieldLabel('Kategori'),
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
                                    : CategoryIcon.tone(category.iconKey)
                                        .foreground,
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
                    const SizedBox(height: 16),
                    const _FieldLabel('Tanggal'),
                    const SizedBox(height: 6),
                    Material(
                      color: AppColors.inputFill,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppTheme.controlRadius),
                        side: const BorderSide(
                          color: AppColors.inputBorder,
                          width: 1.2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _pickDate,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 52),
                          child: Padding(
                            padding: _fieldPadding,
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
                                      _fieldTextStyle,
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
                      ),
                    ),
                    if (widget.extraBottomContent != null) ...[
                      const SizedBox(height: 16),
                      widget.extraBottomContent!,
                    ],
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
                  onPressed: widget.isSaving ? null : _handleSubmit,
                  child: Text(
                    widget.isSaving ? 'Menyimpan...' : widget.submitLabel,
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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
    );
  }
}

class _TransactionTypeSelector extends StatelessWidget {
  const _TransactionTypeSelector({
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
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  onTap: () => onChanged(item.key),
                  borderRadius: BorderRadius.circular(9),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: value == item.key
                          ? AppColors.elevated
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: value == item.key
                          ? Border.all(color: AppColors.border)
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
    required this.textStyle,
    required this.contentPadding,
    required this.onChanged,
    this.errorText,
  });

  final String? value;
  final String hint;
  final List<Wallet> wallets;
  final TextStyle textStyle;
  final EdgeInsets contentPadding;
  final ValueChanged<String?>? onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: AppColors.elevated,
      style: textStyle,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: AppColors.textSecondary,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: textStyle.copyWith(
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary.withValues(alpha: 0.72),
        ),
        contentPadding: contentPadding,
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
                    wallet.isArchived
                        ? '${wallet.name} (diarsipkan)'
                        : wallet.name,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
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

/// Formats digits with dot thousands separators as the user types rupiah values.
class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter();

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
    final formatted = trimmed.isEmpty ? '' : formatRupiahDigits(trimmed);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

String formatRupiahDigits(String digits) {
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
