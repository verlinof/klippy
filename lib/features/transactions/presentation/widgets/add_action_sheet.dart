import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../manual_entry_sheet.dart';

/// Quick action sheet opened by the center `+` button offering OCR screenshot
/// scanning and fast manual transaction entry.
class AddActionSheet extends ConsumerWidget {
  const AddActionSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const AddActionSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final scanLauncher = ref.watch(scanLauncherProvider);
    final pdfImportLauncher = ref.watch(pdfImportLauncherProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Tambah transaksi',
                style: textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ActionTile(
                    icon: Icons.document_scanner_outlined,
                    iconColor: AppColors.accent,
                    iconBackground: AppColors.accentSoft,
                    title: 'Scan mutasi',
                    subtitle:
                        'Baca daftar transaksi dari screenshot BNI, Mandiri, atau GoPay',
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      navigator.pop();
                      if (scanLauncher != null) {
                        await scanLauncher(navigator.context);
                      } else {
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('Fitur scan sedang disiapkan'),
                            ),
                          );
                      }
                    },
                  ),
                  const Divider(height: 1, indent: 64, color: AppColors.border),
                  _ActionTile(
                    icon: Icons.picture_as_pdf_outlined,
                    iconColor: AppColors.warning,
                    iconBackground: AppColors.warningSoft,
                    title: 'Import PDF mutasi',
                    subtitle:
                        'Baca file PDF laporan mutasi (termasuk yang ber-password)',
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      navigator.pop();
                      if (pdfImportLauncher != null) {
                        await pdfImportLauncher(navigator.context);
                      } else {
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('Fitur import PDF sedang disiapkan'),
                            ),
                          );
                      }
                    },
                  ),
                  const Divider(height: 1, indent: 64, color: AppColors.border),
                  _ActionTile(
                    icon: Icons.edit_outlined,
                    iconColor: AppColors.inflow,
                    iconBackground: AppColors.inflowSoft,
                    title: 'Input manual',
                    subtitle: 'Catat pengeluaran, pemasukan, atau transfer',
                    onTap: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      ManualEntrySheet.show(navigator.context);
                    },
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

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: iconColor.withValues(alpha: 0.25)),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
