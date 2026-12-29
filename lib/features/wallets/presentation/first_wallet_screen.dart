import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/category_icon.dart';

/// Clean Graphite first-run screen shown when no wallets exist yet.
class FirstWalletScreen extends ConsumerStatefulWidget {
  const FirstWalletScreen({super.key});

  @override
  ConsumerState<FirstWalletScreen> createState() => _FirstWalletScreenState();
}

class _FirstWalletScreenState extends ConsumerState<FirstWalletScreen> {
  final _nameController = TextEditingController();
  final _balanceController = TextEditingController();

  String _kind = 'bank';
  String? _nameError;
  bool _isSaving = false;

  static const _kinds = [
    (key: 'bank', label: 'Bank'),
    (key: 'ewallet', label: 'E-Wallet'),
    (key: 'cash', label: 'Tunai'),
    (key: 'other', label: 'Lainnya'),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Nama dompet wajib diisi');
      return;
    }

    final initialBalance = _balanceController.text.trim().isEmpty
        ? 0
        : (CurrencyFormatter.parseIdrInput(_balanceController.text) ?? 0);

    setState(() {
      _isSaving = true;
      _nameError = null;
    });

    try {
      final wallet = await ref.read(walletRepositoryProvider).createWallet(
            name: name,
            kind: _kind,
            initialBalance: initialBalance,
          );
      await ref
          .read(preferencesStoreProvider)
          .setString(AppPreferenceKeys.lastWalletId, wallet.id);
      refreshAllData(ref);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.accent,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Buat dompet pertamamu',
                    style: textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Catat mulai dari rekening, e-wallet, atau uang tunai utama. Kamu bisa tambah dompet dan kategori lain kapan saja.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Nama dompet', style: textTheme.labelMedium),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) {
                            if (_nameError != null) {
                              setState(() => _nameError = null);
                            }
                          },
                          decoration: InputDecoration(
                            hintText: 'Contoh: Rekening Utama, Bank 1, Cash',
                            errorText: _nameError,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('Jenis dompet', style: textTheme.labelMedium),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in _kinds)
                              ChoiceChip(
                                selected: _kind == item.key,
                                avatar: Icon(
                                  CategoryIcon.resolve(item.key),
                                  size: 16,
                                  color: _kind == item.key
                                      ? AppColors.accent
                                      : AppColors.textSecondary,
                                ),
                                label: Text(item.label),
                                selectedColor: AppColors.accentSoft,
                                side: BorderSide(
                                  color: _kind == item.key
                                      ? AppColors.accent
                                      : AppColors.border,
                                ),
                                labelStyle: textTheme.labelMedium?.copyWith(
                                  color: _kind == item.key
                                      ? AppColors.accent
                                      : AppColors.textPrimary,
                                  fontWeight: _kind == item.key
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                                onSelected: (_) =>
                                    setState(() => _kind = item.key),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Saldo awal (opsional)',
                          style: textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _balanceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [_FirstWalletRupiahFormatter()],
                          style: AppTypography.tabularFigures(
                            textTheme.titleMedium!,
                          ),
                          decoration: InputDecoration(
                            prefixText: 'Rp ',
                            prefixStyle: AppTypography.tabularFigures(
                              textTheme.titleMedium!.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            hintText: '0',
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _isSaving ? null : _submit,
                          child: Text(
                            _isSaving ? 'Menyimpan...' : 'Mulai pakai Klippy',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FirstWalletRupiahFormatter extends TextInputFormatter {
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
    if (trimmed.isEmpty) {
      return const TextEditingValue();
    }

    final out = StringBuffer();
    for (var i = 0; i < trimmed.length; i++) {
      if (i > 0 && (trimmed.length - i) % 3 == 0) {
        out.write('.');
      }
      out.write(trimmed[i]);
    }
    final formatted = out.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
