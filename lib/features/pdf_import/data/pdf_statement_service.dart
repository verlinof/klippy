import 'package:flutter/services.dart';

/// Metadata for a PDF picked via Android's document picker and staged inside
/// Klippy's private temporary cache.
class PdfPickedFile {
  const PdfPickedFile({
    required this.path,
    required this.name,
  });

  final String path;
  final String name;
}

/// Single text segment extracted from a PDF page with top-left coordinates.
class PdfPageLine {
  const PdfPageLine({
    required this.pageIndex,
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int pageIndex;
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

/// Result returned by [PdfStatementService.extractPdfText].
class PdfExtractResult {
  const PdfExtractResult({
    required this.pageCount,
    required this.lines,
    required this.rawText,
  });

  final int pageCount;
  final List<PdfPageLine> lines;
  final String rawText;

  bool get hasText =>
      rawText.trim().isNotEmpty || lines.any((line) => line.text.trim().isNotEmpty);
}

class PdfPasswordRequiredException implements Exception {
  const PdfPasswordRequiredException([
    this.message = 'PDF ini dilindungi password.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class PdfInvalidPasswordException implements Exception {
  const PdfInvalidPasswordException([
    this.message = 'Password PDF salah. Silakan coba lagi.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class PdfReadException implements Exception {
  const PdfReadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Dart bridge to the offline Android `pdfbox-android` MethodChannel plugin.
class PdfStatementService {
  const PdfStatementService({
    this._channel = const MethodChannel(channelName),
  });

  static const String channelName = 'id.klippy.app/pdf_statement';

  final MethodChannel _channel;

  Future<PdfPickedFile?> pickPdf() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('pickPdf');
      if (result == null) return null;
      final path = result['path'] as String?;
      final name = result['name'] as String?;
      if (path == null || path.isEmpty) return null;
      return PdfPickedFile(
        path: path,
        name: (name == null || name.isEmpty) ? 'mutasi.pdf' : name,
      );
    } on PlatformException catch (e) {
      throw PdfReadException(e.message ?? 'Gagal memilih file PDF.');
    } on MissingPluginException {
      throw const PdfReadException(
        'Fitur import PDF hanya tersedia di aplikasi Android.',
      );
    }
  }

  Future<PdfExtractResult> extractPdfText(
    String path, {
    String? password,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'extractPdfText',
        {
          'path': path,
          if (password != null && password.isNotEmpty) 'password': password,
        },
      );
      if (result == null) {
        throw const PdfReadException('Gagal membaca isi PDF.');
      }

      final pageCount = (result['pageCount'] as num?)?.toInt() ?? 0;
      final rawText = (result['rawText'] as String?) ?? '';
      final rawLines = (result['lines'] as List<dynamic>?) ?? const [];
      final lines = <PdfPageLine>[];

      for (final entry in rawLines) {
        if (entry is! Map) continue;
        final text = (entry['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) continue;
        lines.add(
          PdfPageLine(
            pageIndex: (entry['pageIndex'] as num?)?.toInt() ?? 0,
            text: text,
            left: (entry['left'] as num?)?.toDouble() ?? 0,
            top: (entry['top'] as num?)?.toDouble() ?? 0,
            right: (entry['right'] as num?)?.toDouble() ?? 0,
            bottom: (entry['bottom'] as num?)?.toDouble() ?? 0,
          ),
        );
      }

      return PdfExtractResult(
        pageCount: pageCount,
        lines: lines,
        rawText: rawText,
      );
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'PASSWORD_REQUIRED':
          throw PdfPasswordRequiredException(
            e.message ?? 'PDF ini dilindungi password.',
          );
        case 'INVALID_PASSWORD':
          throw PdfInvalidPasswordException(
            e.message ?? 'Password PDF salah. Silakan coba lagi.',
          );
        default:
          throw PdfReadException(e.message ?? 'Gagal membaca isi PDF.');
      }
    } on MissingPluginException {
      throw const PdfReadException(
        'Fitur import PDF hanya tersedia di aplikasi Android.',
      );
    }
  }

  Future<void> deleteTempPdf(String path) async {
    try {
      await _channel.invokeMethod<bool>('deleteTempPdf', {'path': path});
    } catch (_) {
      // Best-effort cleanup of cached temp file.
    }
  }
}
