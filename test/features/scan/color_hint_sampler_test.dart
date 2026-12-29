import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:klippy/features/scan/domain/color_hint_sampler.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';

img.Image _buildSampleImage({
  required img.ColorRgba8 background,
  required img.ColorRgba8 foreground,
  int width = 80,
  int height = 30,
}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: background);

  // Draw crisp vertical strokes inside the center to mimic digits like "+145.000".
  for (var x = 14; x < width - 14; x += 6) {
    for (var y = 6; y < height - 6; y++) {
      image.setPixel(x, y, foreground);
      image.setPixel(x + 1, y, foreground);
    }
  }
  return image;
}

void main() {
  const box = OcrRect(4, 2, 76, 28);

  group('ColorHintSampler.classifyRegion', () {
    test('detects green text on white light-mode background as income', () {
      final image = _buildSampleImage(
        background: img.ColorRgba8(255, 255, 255, 255),
        foreground: img.ColorRgba8(24, 158, 92, 255),
      );

      expect(ColorHintSampler.classifyRegion(image, box), DirectionHint.income);
    });

    test('detects green text on dark #121418 background as income', () {
      final image = _buildSampleImage(
        background: img.ColorRgba8(18, 20, 24, 255),
        foreground: img.ColorRgba8(56, 193, 141, 255),
      );

      expect(ColorHintSampler.classifyRegion(image, box), DirectionHint.income);
    });

    test('detects red text on white light-mode background as expense', () {
      final image = _buildSampleImage(
        background: img.ColorRgba8(255, 255, 255, 255),
        foreground: img.ColorRgba8(214, 54, 48, 255),
      );

      expect(
        ColorHintSampler.classifyRegion(image, box),
        DirectionHint.expense,
      );
    });

    test('detects red/orange text on dark #121418 background as expense', () {
      final image = _buildSampleImage(
        background: img.ColorRgba8(18, 20, 24, 255),
        foreground: img.ColorRgba8(239, 107, 107, 255),
      );

      expect(
        ColorHintSampler.classifyRegion(image, box),
        DirectionHint.expense,
      );
    });

    test('returns neutral for monochrome black, white, or gray text', () {
      final blackOnWhite = _buildSampleImage(
        background: img.ColorRgba8(255, 255, 255, 255),
        foreground: img.ColorRgba8(28, 30, 34, 255),
      );
      final whiteOnDark = _buildSampleImage(
        background: img.ColorRgba8(18, 20, 24, 255),
        foreground: img.ColorRgba8(242, 244, 247, 255),
      );
      final grayOnDark = _buildSampleImage(
        background: img.ColorRgba8(26, 29, 36, 255),
        foreground: img.ColorRgba8(152, 160, 174, 255),
      );

      expect(
        ColorHintSampler.classifyRegion(blackOnWhite, box),
        DirectionHint.neutral,
      );
      expect(
        ColorHintSampler.classifyRegion(whiteOnDark, box),
        DirectionHint.neutral,
      );
      expect(
        ColorHintSampler.classifyRegion(grayOnDark, box),
        DirectionHint.neutral,
      );
    });

    test('clamps out-of-bounds box safely and returns neutral for empty box', () {
      final image = _buildSampleImage(
        background: img.ColorRgba8(18, 20, 24, 255),
        foreground: img.ColorRgba8(56, 193, 141, 255),
      );

      expect(
        ColorHintSampler.classifyRegion(image, const OcrRect(-20, -10, 200, 100)),
        DirectionHint.income,
      );
      expect(
        ColorHintSampler.classifyRegion(image, const OcrRect(50, 10, 50, 20)),
        DirectionHint.neutral,
      );
    });
  });
}
