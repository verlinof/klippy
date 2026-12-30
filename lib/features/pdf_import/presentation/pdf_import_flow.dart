import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../data/pdf_statement_service.dart';
import 'pdf_import_review_screen.dart';

/// Entry point for picking a bank statement PDF (including password-protected
/// PDFs), unlocking it offline on-device, cleaning up the cached temp file,
/// and pushing [PdfImportReviewScreen].
class PdfImportFlow {
  PdfImportFlow._();

  static Future<void> start(
    BuildContext context, {
    PdfStatementService? service,
  }) async {
    final extracted = await pickAndExtract(context, service: service);
    if (extracted == null || !context.mounted) return;

    await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => PdfImportReviewScreen(
          fileName: extracted.fileName,
          extractResult: extracted.result,
        ),
      ),
    );
  }

  /// Picks a PDF, handles password retries offline, guards against image-only
  /// PDFs, and always deletes the temporary cached PDF before returning.
  static Future<({String fileName, PdfExtractResult result})?> pickAndExtract(
    BuildContext context, {
    PdfStatementService? service,
  }) async {
    final svc = service ?? const PdfStatementService();
    final messenger = ScaffoldMessenger.maybeOf(context);

    final PdfPickedFile? picked;
    try {
      picked = await svc.pickPdf();
    } on PdfReadException catch (e) {
      _showMessage(messenger, e.message);
      return null;
    }

    if (picked == null) return null;

    try {
      if (!context.mounted) return null;
      var password = '';
      String? errorText;
      var attempt = 0;

      while (true) {
        if (!context.mounted) return null;
        final result = await _extractWithProgress(
          context,
          svc: svc,
          path: picked.path,
          password: password.isEmpty ? null : password,
        );

        if (result.data != null) {
          final extract = result.data!;
          if (!extract.hasText) {
            _showMessage(
              messenger,
              'PDF ini tidak berisi teks (kemungkinan hasil scan gambar). Gunakan fitur Scan mutasi screenshot.',
            );
            return null;
          }
          return (fileName: picked.name, result: extract);
        }

        if (result.needsPassword || result.invalidPassword) {
          errorText = attempt == 0 && result.needsPassword
              ? null
              : 'Password salah. Cek lagi lalu coba ulang.';
          attempt++;
          if (!context.mounted) return null;

          final entered = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _PdfPasswordDialog(
              fileName: picked!.name,
              errorText: errorText,
            ),
          );

          if (entered == null) {
            // User cancelled password prompt.
            return null;
          }
          password = entered;
          continue;
        }

        _showMessage(
          messenger,
          result.errorMessage ?? 'Gagal membaca file PDF.',
        );
        return null;
      }
    } finally {
      await svc.deleteTempPdf(picked.path);
    }
  }

  static Future<
      ({
        PdfExtractResult? data,
        bool needsPassword,
        bool invalidPassword,
        String? errorMessage,
      })> _extractWithProgress(
    BuildContext context, {
    required PdfStatementService svc,
    required String path,
    String? password,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    var dialogOpen = true;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.elevated,
          content: Row(
            children: const [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text('Membaca isi PDF mutasi...'),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() => dialogOpen = false);

    try {
      final extract = await svc.extractPdfText(path, password: password);
      return (
        data: extract,
        needsPassword: false,
        invalidPassword: false,
        errorMessage: null,
      );
    } on PdfPasswordRequiredException {
      return (
        data: null,
        needsPassword: true,
        invalidPassword: false,
        errorMessage: null,
      );
    } on PdfInvalidPasswordException {
      return (
        data: null,
        needsPassword: false,
        invalidPassword: true,
        errorMessage: null,
      );
    } on PdfReadException catch (e) {
      return (
        data: null,
        needsPassword: false,
        invalidPassword: false,
        errorMessage: e.message,
      );
    } finally {
      if (dialogOpen && navigator.mounted && navigator.canPop()) {
        navigator.pop();
      }
    }
  }

  static void _showMessage(ScaffoldMessengerState? messenger, String message) {
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PdfPasswordDialog extends StatefulWidget {
  const _PdfPasswordDialog({
    required this.fileName,
    this.errorText,
  });

  final String fileName;
  final String? errorText;

  @override
  State<_PdfPasswordDialog> createState() => _PdfPasswordDialogState();
}

class _PdfPasswordDialogState extends State<_PdfPasswordDialog> {
  final _controller = TextEditingController();
  bool _obscure = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _localError = widget.errorText;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text;
    if (value.isEmpty) {
      setState(() => _localError = 'Masukkan password PDF terlebih dahulu.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: AppColors.elevated,
      title: const Text('PDF dilindungi password'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.fileName,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_localError != null) {
                  setState(() => _localError = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Password PDF',
                hintText: 'Contoh: tanggal lahir DDMMYYYY',
                errorText: _localError,
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.inflow,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Diproses lokal di perangkat — password tidak pernah disimpan atau dikirim ke mana pun.',
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Buka PDF'),
        ),
      ],
    );
  }
}
