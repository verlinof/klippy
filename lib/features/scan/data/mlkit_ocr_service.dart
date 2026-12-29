import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/ocr_models.dart';

/// Pure text and bounding-box extraction result returned by [MlkitOcrService].
class OcrImageResult {
  const OcrImageResult({
    required this.lines,
    required this.rawText,
  });

  final List<OcrLine> lines;
  final String rawText;
}

/// On-device ML Kit OCR wrapper focused strictly on extracting text lines and
/// bounding boxes without decoding image pixels or sampling colors.
class MlkitOcrService {
  const MlkitOcrService();

  Future<OcrImageResult> processImage(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final recognized = await textRecognizer.processImage(inputImage);
      final lines = <OcrLine>[];
      final rawBuffer = StringBuffer();

      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isEmpty) continue;

          final box = line.boundingBox;
          lines.add(
            OcrLine(
              text,
              OcrRect(box.left, box.top, box.right, box.bottom),
            ),
          );

          if (rawBuffer.isNotEmpty) {
            rawBuffer.writeln();
          }
          rawBuffer.write(text);
        }
      }

      return OcrImageResult(
        lines: lines,
        rawText: rawBuffer.toString(),
      );
    } finally {
      await textRecognizer.close();
    }
  }
}
