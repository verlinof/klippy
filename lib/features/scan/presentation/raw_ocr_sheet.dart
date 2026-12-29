import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Bottom sheet displaying the raw text extracted by local ML Kit OCR so the
/// user can inspect or copy it when verifying parsed transactions.
class RawOcrSheet extends StatelessWidget {
  const RawOcrSheet({
    super.key,
    required this.rawText,
  });

  final String rawText;

  static Future<void> show(
    BuildContext context, {
    required String rawText,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => RawOcrSheet(rawText: rawText),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasText = rawText.trim().isNotEmpty;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Teks OCR',
                      style: textTheme.titleLarge,
                    ),
                  ),
                  if (hasText)
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: rawText));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(content: Text('Teks OCR disalin')),
                          );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Salin'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.elevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: hasText
                        ? SelectableText(
                            rawText,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              height: 1.55,
                              color: AppColors.textPrimary,
                            ),
                          )
                        : Text(
                            'Tidak ada teks mentah yang terbaca dari gambar ini.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
