import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/category_icon.dart';
import '../domain/wallet.dart';

/// Bottom sheet for creating, editing, archiving, or restoring a wallet.
class WalletFormSheet extends ConsumerStatefulWidget {
  const WalletFormSheet({super.key, this.wallet});

  final Wallet? wallet;

  static Future<void> show(BuildContext context, {Wallet? wallet}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => WalletFormSheet(wallet: wallet),
    );
  }

  @override
  ConsumerState<WalletFormSheet> createState() => _WalletFormSheetState();
}

class _WalletFormSheetState extends ConsumerState<WalletFormSheet> {
  static const _kinds = [
    (key: 'bank', label: 'Bank'),
    (key: 'ewallet', label: 'E-Wallet'),
    (key: 'cash', label: 'Tunai'),
    (key: 'other', label: 'Lainnya'),
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _initialBalanceController;
  late String _kind;
  String? _nameError;
  bool _isSaving = false;

  bool get _isEditing => widget.wallet != null;

  @override
  void initState() {
    super.initState();
    final wallet = widget.wallet;
    _nameController = TextEditingController(text: wallet?.name ?? '');
    _kind = wallet?.kind ?? 'bank';
    final initial = wallet?.initialBalance ?? 0;
    _initialBalanceController = TextEditingController(
      text: initial == 0 ? '' : _formatWithDots(initial.abs().toString()),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _initialBalanceController.dispose();
    super.dispose();
  }

  int _parseInitialBalance() {
    final raw = _initialBalanceController.text.trim();
    if (raw.isEmpty) return 0;
    return CurrencyFormatter.parseIdrInput(raw) ?? 0;
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Nama dompet wajib diisi');
      return;
    }

    setState(() {
      _isSaving = true;
      _nameError = null;
    });

    try {
      final repo = ref.read(walletRepositoryProvider);
      final initialBalance = _parseInitialBalance();

      if (_isEditing) {
        await repo.updateWallet(
          id: widget.wallet!.id,
          name: name,
          kind: _kind,
          initialBalance: initialBalance,
        );
      } else {
        await repo.createWallet(
          name: name,
          kind: _kind,
          initialBalance: initialBalance,
        );
      }

      refreshAllData(ref);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _isEditing ? 'Dompet diperbarui' : 'Dompet ditambahkan',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _toggleArchive() async {
    final wallet = widget.wallet;
    if (wallet == null) return;

    final archiving = !wallet.isArchived;
    if (archiving && wallet.balance != 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Arsipkan ${wallet.name}?'),
          content: Text(
            'Dompet ini masih memiliki saldo ${CurrencyFormatter.formatIdr(wallet.balance)}. '
            'Dompet akan disembunyikan dari Beranda dan pilihan input, tetapi seluruh riwayat transaksi tetap tampil di Riwayat & Laporan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: const Color(0xFF1F160A),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Arsipkan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    await ref.read(walletRepositoryProvider).archiveWallet(wallet.id, archiving);
    refreshAllData(ref);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            archiving
                ? 'Dompet "${wallet.name}" diarsipkan'
                : 'Dompet "${wallet.name}" dipulihkan',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final wallet = widget.wallet;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit dompet' : 'Tambah dompet',
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Text('Nama dompet', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                  color: AppColors.textPrimary,
                ),
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  hintText: 'Contoh: BCA, OVO, Dompet saku',
                  errorText: _nameError,
                ),
              ),
              const SizedBox(height: 14),
              Text('Jenis', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in _kinds)
                    ChoiceChip(
                      selected: _kind == kind.key,
                      avatar: Icon(
                        CategoryIcon.resolve(kind.key),
                        size: 16,
                        color: _kind == kind.key
                            ? AppColors.accent
                            : AppColors.textSecondary,
                      ),
                      label: Text(kind.label),
                      selectedColor: AppColors.accentSoft,
                      side: BorderSide(
                        color: _kind == kind.key
                            ? AppColors.accent
                            : AppColors.border,
                      ),
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: _kind == kind.key
                            ? AppColors.accent
                            : AppColors.textPrimary,
                      ),
                      onSelected: (_) => setState(() => _kind = kind.key),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Saldo awal', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                controller: _initialBalanceController,
                keyboardType: TextInputType.number,
                inputFormatters: [_DigitsDotsFormatter()],
                style: AppTypography.tabularFigures(
                  const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    color: AppColors.textPrimary,
                  ),
                ),
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  prefixStyle: AppTypography.tabularFigures(
                    const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  hintText: '0',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isSaving ? null : _save,
                child: Text(
                  _isSaving
                      ? 'Menyimpan...'
                      : _isEditing
                          ? 'Simpan perubahan'
                          : 'Tambah dompet',
                ),
              ),
              if (wallet != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _toggleArchive,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: wallet.isArchived
                        ? AppColors.accent
                        : AppColors.warning,
                    side: BorderSide(
                      color: wallet.isArchived
                          ? AppColors.accent.withValues(alpha: 0.4)
                          : AppColors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  icon: Icon(
                    wallet.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                    size: 18,
                  ),
                  label: Text(
                    wallet.isArchived
                        ? 'Pulihkan dompet'
                        : 'Arsipkan dompet',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DigitsDotsFormatter extends TextInputFormatter {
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
    final trimmed = buffer.toString().replaceFirst(RegExp(r'^0+'), '');
    if (trimmed.isEmpty) return const TextEditingValue();
    final formatted = _formatWithDots(trimmed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

String _formatWithDots(String digits) {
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
