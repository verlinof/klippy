import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Generates supersampled anti-aliased PNG launcher icons matching
/// `res/drawable/ic_launcher_foreground.xml` and `ic_launcher_background.xml`.
void main() {
  const superSize = 1024;
  final master = _renderIcon(superSize);

  final iconDir = Directory('assets/icon');
  if (!iconDir.existsSync()) {
    iconDir.createSync(recursive: true);
  }
  File('assets/icon/klippy_icon.png').writeAsBytesSync(img.encodePng(master));

  const densities = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };

  for (final entry in densities.entries) {
    final resized = img.copyResize(
      master,
      width: entry.value,
      height: entry.value,
      interpolation: img.Interpolation.cubic,
    );
    final outPath =
        'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png';
    File(outPath).writeAsBytesSync(img.encodePng(resized));
    stdout.writeln('Generated $outPath (${entry.value}x${entry.value})');
  }
}

img.Image _renderIcon(int size) {
  // Coordinates defined on the same 108x108 viewport as Android adaptive icon.
  final out = img.Image(width: size, height: size);
  final scale = size / 108.0;

  // Colors matching Klippy Graphite palette.
  const bg = (20, 23, 29); // #14171D
  const plate = (29, 34, 43); // #1D222B
  const plateBorder = (47, 54, 68); // #2F3644
  const white = (242, 244, 247); // #F2F4F7
  const cobalt = (82, 148, 255); // #5294FF

  // Signed distance helpers for crisp anti-aliased rendering.
  double sdRoundBox(double px, double py, double cx, double cy, double hx,
      double hy, double r) {
    final dx = (px - cx).abs() - hx + r;
    final dy = (py - cy).abs() - hy + r;
    final outside = math.sqrt(math.max(dx, 0) * math.max(dx, 0) +
        math.max(dy, 0) * math.max(dy, 0));
    final inside = math.min(math.max(dx, dy), 0);
    return outside + inside - r;
  }

  double sdSegment(
      double px, double py, double ax, double ay, double bx, double by) {
    final pax = px - ax;
    final pay = py - ay;
    final bax = bx - ax;
    final bay = by - ay;
    final denom = bax * bax + bay * bay;
    final h = ((pax * bax + pay * bay) / denom).clamp(0.0, 1.0);
    final dx = pax - bax * h;
    final dy = pay - bay * h;
    return math.sqrt(dx * dx + dy * dy);
  }

  (int, int, int) blend(
      (int, int, int) dst, (int, int, int) src, double alpha) {
    final a = alpha.clamp(0.0, 1.0);
    return (
      (dst.$1 * (1 - a) + src.$1 * a).round(),
      (dst.$2 * (1 - a) + src.$2 * a).round(),
      (dst.$3 * (1 - a) + src.$3 * a).round(),
    );
  }

  final aa = 1.1 / scale;

  for (var y = 0; y < size; y++) {
    final py = (y + 0.5) / scale;
    for (var x = 0; x < size; x++) {
      final px = (x + 0.5) / scale;
      var col = bg;

      // Subtle rounded square plate centered at (54, 54), size 64x64, r=14.
      final dPlate = sdRoundBox(px, py, 54, 54, 31, 31, 13);
      if (dPlate < aa) {
        final fillAlpha = ((aa - dPlate) / (2 * aa)).clamp(0.0, 1.0);
        col = blend(col, plate, fillAlpha);
      }
      final dBorder = (dPlate).abs() - 0.85;
      if (dBorder < aa) {
        final borderAlpha = ((aa - dBorder) / (2 * aa)).clamp(0.0, 1.0);
        col = blend(col, plateBorder, borderAlpha);
      }

      // Off-white vertical stem: (40, 36) -> (40, 72), radius 4.4
      final dStem = sdSegment(px, py, 40, 36, 40, 72) - 4.4;
      if (dStem < aa) {
        final a = ((aa - dStem) / (2 * aa)).clamp(0.0, 1.0);
        col = blend(col, white, a);
      }

      // Cobalt geometric clip-chevron: (69, 36) -> (52, 54) -> (69, 72), radius 4.4
      final dTop = sdSegment(px, py, 69, 36, 52, 54) - 4.4;
      final dBot = sdSegment(px, py, 52, 54, 69, 72) - 4.4;
      final dChev = math.min(dTop, dBot);
      if (dChev < aa) {
        final a = ((aa - dChev) / (2 * aa)).clamp(0.0, 1.0);
        col = blend(col, cobalt, a);
      }

      out.setPixelRgb(x, y, col.$1, col.$2, col.$3);
    }
  }

  return out;
}
