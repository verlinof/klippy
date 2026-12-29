import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Vector brand mark for Klippy matching `res/drawable/ic_launcher_foreground.xml`.
class KlippyLogo extends StatelessWidget {
  const KlippyLogo({
    super.key,
    this.size = 48,
    this.showPlate = true,
  });

  final double size;
  final bool showPlate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _KlippyLogoPainter(showPlate: showPlate),
      ),
    );
  }
}

class _KlippyLogoPainter extends CustomPainter {
  const _KlippyLogoPainter({required this.showPlate});

  final bool showPlate;

  @override
  void paint(Canvas canvas, Size size) {
    // Same 108x108 coordinate space as Android adaptive icon foreground,
    // scaled tightly around the 62x62 plate so it fits widget bounds cleanly.
    final double scale = showPlate ? size.width / 66.0 : size.width / 46.0;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-54, -54);

    if (showPlate) {
      final plateRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(23, 23, 62, 62),
        const Radius.circular(14),
      );
      canvas.drawRRect(
        plateRect,
        Paint()..color = const Color(0xFF1D222B),
      );
      canvas.drawRRect(
        plateRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF2F3644),
      );
    }

    // Primary off-white vertical stem (ledger spine / K stem).
    canvas.drawLine(
      const Offset(40, 36),
      const Offset(40, 72),
      Paint()
        ..color = AppColors.textPrimary
        ..strokeWidth = 8.4
        ..strokeCap = StrokeCap.round,
    );

    // Cobalt geometric clip-chevron.
    final chevronPath = Path()
      ..moveTo(68, 36)
      ..lineTo(52, 54)
      ..lineTo(68, 72);
    canvas.drawPath(
      chevronPath,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KlippyLogoPainter oldDelegate) =>
      oldDelegate.showPlate != showPlate;
}
