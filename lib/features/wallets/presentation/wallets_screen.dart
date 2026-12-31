import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/section_header.dart';
import '../../settings/presentation/settings_screen.dart';
import '../domain/wallet.dart';
import 'wallet_form_sheet.dart';

/// Dompet tab dedicated purely to managing active and archived wallets, with
/// the "Tambah dompet" action anchored right beneath the wallet list and a
/// clear Settings entry in the header.
class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({super.key});

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  bool _showArchived = false;

  String _kindLabel(String kind) {
    return switch (kind) {
      'bank' => 'Bank',
      'ewallet' => 'E-Wallet',
      'cash' => 'Tunai',
      _ => 'Lainnya',
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(allWalletsProvider);
    final hideBalance = ref.watch(hideBalanceProvider).value ?? false;

    final allWallets = walletsAsync.value ?? const <Wallet>[];
    final activeWallets = allWallets.where((w) => !w.isArchived).toList();
    final archivedWallets = allWallets.where((w) => w.isArchived).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                Text('Dompet', style: textTheme.headlineSmall),
                const Spacer(),
                IconButton(
                  tooltip: 'Pengaturan',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                  style: IconButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(
                    Icons.settings_outlined,
                    size: 22,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SectionHeader(
              title: 'Dompet aktif',
              trailingLabel: '${activeWallets.length}',
              padding: const EdgeInsets.only(bottom: 10),
            ),
            if (activeWallets.isNotEmpty) ...[
              Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < activeWallets.length; i++) ...[
                      _WalletRow(
                        wallet: activeWallets[i],
                        kindLabel: _kindLabel(activeWallets[i].kind),
                        hidden: hideBalance,
                        onTap: () => WalletFormSheet.show(
                          context,
                          wallet: activeWallets[i],
                        ),
                      ),
                      if (i < activeWallets.length - 1)
                        const Divider(
                          height: 1,
                          indent: 66,
                          endIndent: 16,
                          color: AppColors.border,
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: () => WalletFormSheet.show(context),
              icon: const Icon(Icons.add_outlined, size: 18),
              label: Text(
                activeWallets.isEmpty
                    ? 'Tambah dompet pertama'
                    : 'Tambah dompet',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.border),
              ),
            ),
            if (archivedWallets.isNotEmpty) ...[
              const SizedBox(height: 24),
              InkWell(
                onTap: () => setState(() => _showArchived = !_showArchived),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Dompet diarsipkan (${archivedWallets.length})',
                          style: textTheme.titleSmall,
                        ),
                      ),
                      Icon(
                        _showArchived
                            ? Icons.expand_less_outlined
                            : Icons.expand_more_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showArchived) ...[
                const SizedBox(height: 6),
                Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < archivedWallets.length; i++) ...[
                        _WalletRow(
                          wallet: archivedWallets[i],
                          kindLabel: _kindLabel(archivedWallets[i].kind),
                          hidden: hideBalance,
                          muted: true,
                          trailingAction: TextButton(
                            onPressed: () async {
                              await ref
                                  .read(walletRepositoryProvider)
                                  .archiveWallet(archivedWallets[i].id, false);
                              refreshAllData(ref);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Dompet "${archivedWallets[i].name}" dipulihkan',
                                    ),
                                  ),
                                );
                            },
                            child: const Text('Pulihkan'),
                          ),
                          onTap: () => WalletFormSheet.show(
                            context,
                            wallet: archivedWallets[i],
                          ),
                        ),
                        if (i < archivedWallets.length - 1)
                          const Divider(
                            height: 1,
                            indent: 66,
                            endIndent: 16,
                            color: AppColors.border,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _WalletRow extends StatelessWidget {
  const _WalletRow({
    required this.wallet,
    required this.kindLabel,
    required this.hidden,
    required this.onTap,
    this.muted = false,
    this.trailingAction,
  });

  final Wallet wallet;
  final String kindLabel;
  final bool hidden;
  final VoidCallback onTap;
  final bool muted;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CategoryIcon.badge(
              wallet.kind,
              size: 36,
              iconSize: 18,
              backgroundColor: AppColors.elevated,
              iconColor:
                  muted ? AppColors.textSecondary : AppColors.iconMuted,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    wallet.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: muted
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    kindLabel,
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (trailingAction != null)
              trailingAction!
            else
              AmountText(
                wallet.balance,
                hidden: hidden,
                color: muted ? AppColors.textSecondary : AppColors.textPrimary,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
