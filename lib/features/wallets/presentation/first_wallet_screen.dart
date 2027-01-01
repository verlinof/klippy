import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/klippy_logo.dart';
import '../../transactions/presentation/widgets/transaction_form_sheet.dart';
import 'backup_screen.dart';

/// First-run onboarding screen shown when no wallets exist yet.
///
/// Shares the exact rounded outlined input styling and `RupiahInputFormatter`
/// from [TransactionFormSheet], and offers a direct restore button for users
/// migrating from a JSON backup.
class FirstWalletScreen extends ConsumerStatefulWidget {
  const FirstWalletScreen({super.key});

  @override
  ConsumerState<FirstWalletScreen> createState() => _FirstWalletScreenState();
}

class _FirstWalletScreenState extends ConsumerState<FirstWalletScreen> {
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

  void _openBackupRestore() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const BackupScreen(popOnRestore: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand row
                      Row(
                        children: [
                          const KlippyLogo(size: 32),
                          const SizedBox(width: 10),
                          Text(
                            'Klippy',
                            style: textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 13,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '100% offline',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: constraints.maxHeight > 680 ? 48 : 28),

                      // Hero heading directly on open canvas
                      Text(
                        'Buat dompet pertamamu',
                        style: textTheme.displaySmall?.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          height: 1.18,
                          letterSpacing: -0.7,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mulai dari rekening, e-wallet, atau tunai utamamu.',
                        style: textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 32),

                      // Wallet name
                      Text(
                        'Nama dompet',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        style: _fieldTextStyle,
                        onChanged: (_) {
                          if (_nameError != null) {
                            setState(() => _nameError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Misal: BNI, Mandiri, GoPay',
                          hintStyle: _fieldTextStyle.copyWith(
                            fontWeight: FontWeight.w400,
                            color:
                                AppColors.textSecondary.withValues(alpha: 0.72),
                          ),
                          contentPadding: _fieldPadding,
                          errorText: _nameError,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Symmetrical 4-column kind selector
                      Text(
                        'Jenis dompet',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < _kinds.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _KindTile(
                                icon: CategoryIcon.resolve(_kinds[i].key),
                                label: _kinds[i].label,
                                selected: _kind == _kinds[i].key,
                                onTap: () =>
                                    setState(() => _kind = _kinds[i].key),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Initial balance — identical size & style as wallet name
                      Text(
                        'Saldo awal (opsional)',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _balanceController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (!_isSaving) _submit();
                        },
                        inputFormatters: const [RupiahInputFormatter()],
                        style: AppTypography.tabularFigures(_fieldTextStyle),
                        decoration: InputDecoration(
                          prefixText: 'Rp ',
                          prefixStyle: AppTypography.tabularFigures(
                            _fieldTextStyle.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          hintText: '0',
                          hintStyle: AppTypography.tabularFigures(
                            _fieldTextStyle.copyWith(
                              fontWeight: FontWeight.w400,
                              color: AppColors.textSecondary
                                  .withValues(alpha: 0.72),
                            ),
                          ),
                          contentPadding: _fieldPadding,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            12,
            24,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: _isSaving ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: Text(
                      _isSaving ? 'Menyimpan...' : 'Mulai pakai Klippy',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : _openBackupRestore,
                    icon: const Icon(Icons.restore_outlined, size: 18),
                    label: const Text('Pulihkan dari backup JSON'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Data tersimpan lokal di HP. Tanpa akun, tanpa server.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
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

class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.accent : AppColors.textSecondary;

    return Material(
      color: selected ? AppColors.accentSoft : AppColors.inputFill,
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.inputBorder,
              width: selected ? 1.5 : 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
