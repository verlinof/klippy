import 'dart:math' as math;

import 'package:image/image.dart' as img;

import 'ocr_models.dart';

class ColorHintSampler {
  ColorHintSampler._();

  static const double _minContrastFromBg = 0.12;
  static const double _minSaturation = 0.25;
  static const double _minValue = 0.18;
  static const int _minColoredPixels = 3;
  static const double _dominanceRatio = 0.55;
  static const int _maxSampleSpan = 160;

  static DirectionHint classifyRegion(img.Image image, OcrRect box) {
    if (image.width <= 0 || image.height <= 0) {
      return DirectionHint.neutral;
    }

    final left = box.left.floor().clamp(0, image.width - 1);
    final top = box.top.floor().clamp(0, image.height - 1);
    final right = box.right.ceil().clamp(0, image.width - 1);
    final bottom = box.bottom.ceil().clamp(0, image.height - 1);

    final width = right - left + 1;
    final height = bottom - top + 1;
    if (box.width <= 0 || box.height <= 0 || width < 2 || height < 2) {
      return DirectionHint.neutral;
    }

    final stepX = math.max(1, (width / _maxSampleSpan).ceil());
    final stepY = math.max(1, (height / _maxSampleSpan).ceil());

    final borderLuminances = <double>[];
    final allLuminances = <double>[];

    for (var y = top; y <= bottom; y += stepY) {
      for (var x = left; x <= right; x += stepX) {
        final pixel = image.getPixel(x, y);
        final r = pixel.rNormalized.toDouble().clamp(0.0, 1.0);
        final g = pixel.gNormalized.toDouble().clamp(0.0, 1.0);
        final b = pixel.bNormalized.toDouble().clamp(0.0, 1.0);
        final lum = _relativeLuminance(r, g, b);
        allLuminances.add(lum);

        final isBorder =
            x == left || x + stepX > right || y == top || y + stepY > bottom;
        if (isBorder) {
          borderLuminances.add(lum);
        }
      }
    }

    if (allLuminances.isEmpty) {
      return DirectionHint.neutral;
    }

    final bgLum = _median(
      borderLuminances.isNotEmpty ? borderLuminances : allLuminances,
    );

    var greenWeight = 0.0;
    var redWeight = 0.0;
    var greenCount = 0;
    var redCount = 0;
    var totalSampled = 0;

    for (var y = top; y <= bottom; y += stepY) {
      for (var x = left; x <= right; x += stepX) {
        totalSampled++;
        final pixel = image.getPixel(x, y);
        final r = pixel.rNormalized.toDouble().clamp(0.0, 1.0);
        final g = pixel.gNormalized.toDouble().clamp(0.0, 1.0);
        final b = pixel.bNormalized.toDouble().clamp(0.0, 1.0);

        final lum = _relativeLuminance(r, g, b);
        final contrast = (lum - bgLum).abs();
        if (contrast < _minContrastFromBg) {
          continue;
        }

        final hsv = _rgbToHsv(r, g, b);
        if (hsv.saturation < _minSaturation || hsv.value < _minValue) {
          continue;
        }

        final hue = hsv.hue;
        final weight = hsv.saturation * contrast;

        if (hue >= 85.0 && hue <= 175.0) {
          greenCount++;
          greenWeight += weight;
        } else if (hue <= 32.0 || hue >= 330.0) {
          redCount++;
          redWeight += weight;
        }
      }
    }

    final totalColored = greenCount + redCount;
    if (totalColored < _minColoredPixels) {
      return DirectionHint.neutral;
    }

    // Protect against stray 3-pixel noise in very large boxes.
    final coloredRatio = totalColored / math.max(1, totalSampled);
    if (coloredRatio < 0.005 && totalColored < 10) {
      return DirectionHint.neutral;
    }

    final totalWeight = greenWeight + redWeight;
    if (totalWeight <= 0) {
      return DirectionHint.neutral;
    }

    if (greenWeight > redWeight && greenWeight >= _dominanceRatio * totalWeight) {
      return DirectionHint.income;
    }
    if (redWeight > greenWeight && redWeight >= _dominanceRatio * totalWeight) {
      return DirectionHint.expense;
    }

    return DirectionHint.neutral;
  }

  static double _relativeLuminance(double r, double g, double b) {
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double _median(List<double> values) {
    final sorted = List<double>.from(values)..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) {
      return sorted[mid];
    }
    return (sorted[mid - 1] + sorted[mid]) / 2;
  }

  static _Hsv _rgbToHsv(double r, double g, double b) {
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;

    double hue;
    if (delta == 0) {
      hue = 0;
    } else if (maxC == r) {
      hue = 60 * (((g - b) / delta) % 6);
    } else if (maxC == g) {
      hue = 60 * (((b - r) / delta) + 2);
    } else {
      hue = 60 * (((r - g) / delta) + 4);
    }
    if (hue < 0) {
      hue += 360;
    }

    final saturation = maxC == 0 ? 0.0 : delta / maxC;
    return _Hsv(hue: hue, saturation: saturation, value: maxC);
  }
}

class _Hsv {
  const _Hsv({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  final double hue;
  final double saturation;
  final double value;
}
