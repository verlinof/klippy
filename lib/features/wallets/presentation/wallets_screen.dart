import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/section_header.dart';
import '../../categories/presentation/categories_screen.dart';
import '../domain/wallet.dart';
import 'backup_screen.dart';
import 'wallet_form_sheet.dart';

/// Dompet (Wallets & Settings) tab with wallet management, archived section,
/// categories link, and offline preferences.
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
    final hideBalance = ref.watch(hideBalanceProvider).asData?.value ?? false;

    final allWallets = walletsAsync.asData?.value ?? const <Wallet>[];
    final activeWallets = allWallets.where((w) => !w.isArchived).toList();
    final archivedWallets = allWallets.where((w) => w.isArchived).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              children: [
                Text('Dompet', style: textTheme.headlineSmall),
                const Spacer(),
                IconButton(
                  tooltip: 'Tambah dompet',
                  onPressed: () => WalletFormSheet.show(context),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.elevated,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size(38, 38),
                  ),
                  icon: const Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SectionHeader(
              title: 'Dompet aktif',
              trailingLabel: '${activeWallets.length}',
              padding: const EdgeInsets.only(bottom: 10),
            ),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: activeWallets.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: TextButton.icon(
                          onPressed: () => WalletFormSheet.show(context),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Tambah dompet pertama'),
                        ),
                      ),
                    )
                  : Column(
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
                              indent: 64,
                              endIndent: 14,
                              color: AppColors.border,
                            ),
                        ],
                      ],
                    ),
            ),
            if (archivedWallets.isNotEmpty) ...[
              const SizedBox(height: 18),
              InkWell(
                onTap: () => setState(() => _showArchived = !_showArchived),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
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
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showArchived) ...[
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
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
                            indent: 64,
                            endIndent: 14,
                            color: AppColors.border,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 24),
            const SectionHeader(
              title: 'Pengaturan',
              padding: EdgeInsets.only(bottom: 10),
            ),
            Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: CategoryIcon.badge(
                      'other',
                      size: 36,
                      iconSize: 18,
                      backgroundColor: AppColors.accentSoft,
                      iconColor: AppColors.accent,
                      borderColor: AppColors.accent.withValues(alpha: 0.25),
                    ),
                    title: Text(
                      'Kategori & kata kunci',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'Kelola kategori otomatis saat scan mutasi',
                      style: textTheme.bodySmall,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CategoriesScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 64, color: AppColors.border),
                  ListTile(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.elevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(
                        Icons.backup_outlined,
                        size: 18,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    title: Text(
                      'Backup & pulihkan data',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'Ekspor atau impor seluruh data SQLite (JSON)',
                      style: textTheme.bodySmall,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const BackupScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const SectionHeader(
              title: 'Preferensi',
              padding: EdgeInsets.only(bottom: 10),
            ),
            Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    value: hideBalance,
                    onChanged: (value) => ref
                        .read(hideBalanceProvider.notifier)
                        .setHidden(value),
                    secondary: const Icon(
                      Icons.visibility_off_outlined,
                      color: AppColors.textSecondary,
                      size: 20,
                    ),
                    title: Text(
                      'Sembunyikan saldo saat dibuka',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'Samarkan nominal saldo di Beranda dan Laporan',
                      style: textTheme.bodySmall,
                    ),
                  ),
                  const Divider(height: 1, indent: 56, color: AppColors.border),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.inflowSoft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.inflow.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Icon(
                            Icons.offline_pin_outlined,
                            color: AppColors.inflow,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'OCR offline siap',
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Screenshot mutasi diproses langsung di perangkat tanpa mengirim data ke server.',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            CategoryIcon.badge(
              wallet.kind,
              size: 38,
              iconSize: 18,
              iconColor: muted ? AppColors.textSecondary : AppColors.textPrimary,
            ),
            const SizedBox(width: 12),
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
