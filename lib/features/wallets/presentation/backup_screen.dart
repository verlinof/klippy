import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../core/database/backup_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/section_header.dart';

/// Backup & restore screen for exporting/importing the full local SQLite
/// database as versioned JSON.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.popOnRestore = false});

  /// When `true` (e.g. launched from first-run onboarding), pops back to the
  /// shell right after a successful restore so the user lands directly on Home.
  final bool popOnRestore;

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final _importController = TextEditingController();
  bool _isExporting = false;
  bool _isRestoring = false;
  BackupPayload? _preview;
  String? _importError;
  RestoreMode _restoreMode = RestoreMode.replace;

  @override
  void dispose() {
    _importController.dispose();
    super.dispose();
  }

  Future<void> _exportFile() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final jsonText = await ref.read(backupServiceProvider).exportJson();
      final dir = await getTemporaryDirectory();
      final now = DateTime.now();
      final stamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final file = File(p.join(dir.path, 'klippy-backup-$stamp.json'));
      await file.writeAsString(jsonText, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Backup data Klippy ($stamp)',
        ),
      );
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal membuat backup: $error')),
        );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _copyJson() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final jsonText = await ref.read(backupServiceProvider).exportJson();
      await Clipboard.setData(ClipboardData(text: jsonText));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Backup JSON disalin ke clipboard'),
          ),
        );
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal menyalin backup: $error')),
        );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _importError = 'Clipboard masih kosong.';
        _preview = null;
      });
      return;
    }
    _importController.text = text;
    _validatePreview(text);
  }

  void _validatePreview(String text) {
    try {
      final parsed = ref.read(backupServiceProvider).parseAndValidate(text);
      setState(() {
        _preview = parsed;
        _importError = null;
      });
    } on BackupFormatException catch (e) {
      setState(() {
        _preview = null;
        _importError = e.message;
      });
    }
  }

  Future<void> _runRestore() async {
    final payload = _preview;
    if (payload == null || _isRestoring) return;

    if (_restoreMode == RestoreMode.replace) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Ganti semua data?'),
          content: Text(
            'Data saat ini akan diganti dengan backup (${payload.walletCount} dompet, ${payload.categoryCount} kategori, ${payload.transactionCount} transaksi).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: const Color(0xFF280C0E),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Ganti data'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _isRestoring = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(backupServiceProvider)
          .restore(payload, mode: _restoreMode);
      refreshAllData(ref);
      if (!mounted) return;
      setState(() {
        _importController.clear();
        _preview = null;
        _importError = null;
      });
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            persist: false,
            content: Text(
              result.mode == RestoreMode.replace
                  ? 'Berhasil memulihkan ${result.transactionsCount} transaksi'
                  : 'Berhasil menggabungkan ${result.transactionsCount} transaksi baru',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      if (widget.popOnRestore && mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal memulihkan data: $error')),
        );
    } finally {
      if (mounted) {
        setState(() => _isRestoring = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final walletsCount = ref.watch(allWalletsProvider).asData?.value.length ?? 0;
    final categoriesCount =
        ref.watch(categoriesProvider).asData?.value.length ?? 0;
    final preview = _preview;

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & pulihkan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    size: 19,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Backup menyimpan semua dompet, kategori, kata kunci OCR, transaksi, dan preferensi ke format JSON lokal — aman untuk pindah HP atau reset perangkat.',
                    style: textTheme.bodySmall?.copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Ekspor data',
            trailingLabel: '$walletsCount dompet, $categoriesCount kategori',
            padding: const EdgeInsets.only(bottom: 10),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: _isExporting ? null : _exportFile,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(
                    _isExporting
                        ? 'Menyiapkan backup...'
                        : 'Bagikan file backup (.json)',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _isExporting ? null : _copyJson,
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Salin teks backup JSON'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(
            title: 'Impor & pulihkan',
            padding: EdgeInsets.only(bottom: 10),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tempel isi file backup JSON',
                        style: textTheme.labelMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: const Text('Tempel'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _importController,
                  minLines: 4,
                  maxLines: 7,
                  onChanged: (value) {
                    if (value.trim().isEmpty) {
                      setState(() {
                        _preview = null;
                        _importError = null;
                      });
                    } else {
                      _validatePreview(value);
                    }
                  },
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: '{"app": "klippy", "schemaVersion": 1, ...}',
                    errorText: _importError,
                  ),
                ),
                if (preview != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.inflowSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.inflow.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Backup valid',
                          style: textTheme.titleSmall?.copyWith(
                            color: AppColors.inflow,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Dibuat ${DateFormatter.fullDate(preview.exportedAt)}',
                          style: AppTypography.tabularFigures(
                            textTheme.bodySmall!,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${preview.walletCount} dompet, ${preview.categoryCount} kategori, ${preview.transactionCount} transaksi',
                          style: AppTypography.tabularFigures(
                            textTheme.bodyMedium!.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Mode pemulihan', style: textTheme.labelMedium),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _ModeOption(
                        label: 'Ganti semua',
                        selected: _restoreMode == RestoreMode.replace,
                        onTap: () =>
                            setState(() => _restoreMode = RestoreMode.replace),
                      ),
                      const SizedBox(width: 8),
                      _ModeOption(
                        label: 'Gabungkan',
                        selected: _restoreMode == RestoreMode.merge,
                        onTap: () =>
                            setState(() => _restoreMode = RestoreMode.merge),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _restoreMode == RestoreMode.replace
                        ? 'Cocok saat pindah HP atau reset: semua data lama diganti dengan isi backup.'
                        : 'Data yang sudah ada tetap aman; hanya ID baru yang ditambahkan.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _isRestoring ? null : _runRestore,
                    child: Text(
                      _isRestoring ? 'Memulihkan...' : 'Pulihkan data',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? AppColors.accentSoft : AppColors.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? AppColors.accent : AppColors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
