import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../data/image_picker_service.dart';
import 'scan_review_screen.dart';

/// Entry point for picking a mutation screenshot from `Galeri` or `Kamera` and
/// pushing [ScanReviewScreen].
class ScanFlow {
  ScanFlow._();

  static Future<void> start(
    BuildContext context, {
    String? initialSource,
    ImagePickerService? pickerService,
  }) async {
    final picker = pickerService ?? ImagePickerService();
    final source = initialSource ?? await showSourceSheet(context);
    if (source == null || !context.mounted) return;

    final file = await _pickFile(picker, source);
    if (file == null || !context.mounted) return;

    await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => ScanReviewScreen(imageFile: file),
      ),
    );
  }

  /// Opens the `Galeri` / `Kamera` picker sheet and returns the chosen [File].
  static Future<File?> showSourcePickerAndPick(
    BuildContext context, {
    ImagePickerService? pickerService,
  }) async {
    final picker = pickerService ?? ImagePickerService();
    final source = await showSourceSheet(context);
    if (source == null) return null;
    return _pickFile(picker, source);
  }

  static Future<String?> showSourceSheet(BuildContext context) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ScanSourceSheet(),
    );
  }

  static Future<File?> _pickFile(
    ImagePickerService picker,
    String source,
  ) {
    return switch (source) {
      'camera' => picker.pickFromCamera(),
      _ => picker.pickFromGallery(),
    };
  }
}

class _ScanSourceSheet extends StatelessWidget {
  const _ScanSourceSheet();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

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
                'Pilih sumber gambar',
                style: textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Gambar diproses lokal di perangkat untuk membaca teks dan nominal transaksi.',
                style: textTheme.bodySmall,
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
                  _SourceTile(
                    icon: Icons.photo_library_outlined,
                    iconColor: AppColors.accent,
                    iconBackground: AppColors.accentSoft,
                    title: 'Galeri',
                    subtitle: 'Pilih screenshot mutasi yang sudah tersimpan',
                    onTap: () => Navigator.of(context).pop('gallery'),
                  ),
                  const Divider(height: 1, indent: 64, color: AppColors.border),
                  _SourceTile(
                    icon: Icons.photo_camera_outlined,
                    iconColor: AppColors.inflow,
                    iconBackground: AppColors.inflowSoft,
                    title: 'Kamera',
                    subtitle: 'Foto struk atau layar mutasi secara langsung',
                    onTap: () => Navigator.of(context).pop('camera'),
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

class _SourceTile extends StatelessWidget {
  const _SourceTile({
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
                  Text(title, style: textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(subtitle, style: textTheme.bodySmall),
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
