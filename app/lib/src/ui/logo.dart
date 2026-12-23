import 'package:flutter/material.dart';

/// NEJDownloader markası için ana renkler.
class BrandColors {
  const BrandColors._();

  static const Color primary = Color(0xFFD92335);
  static const Color gradientTop = Color(0xFFE52D40);
  static const Color gradientBottom = Color(0xFF9E1322);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pureBlack = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF101012);
  static const Color lightSurface = Color(0xFFF5F5F7);
  static const Color accentLight = Color(0xFFFFD6DA);
}

/// Uygulama logosu. İkonlar da aynı çizimden üretilir (`tool/generate_icons_test.dart`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'NEJDownloader logosu',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: LogoPainter()),
      ),
    );
  }
}

/// Kırmızı zemin üzerinde özgün kalın beyaz **NEJ** monogramı (üst bant) ve
/// belirgin aşağı yönlü beyaz **indirme oku + tepsi** (alt bant).
/// 16px gibi küçük ikon boyutlarında da yüksek kontrast ve net boşlukla okunur.
class LogoPainter extends CustomPainter {
  const LogoPainter({this.background = true, this.margin = 0, this.scale = 1});

  /// Yanlış ise yalnızca işaret çizilir (Android uyarlanabilir ikonu için).
  final bool background;

  /// Tuval kenarından kesirli boşluk (macOS ikon ızgarası için).
  final double margin;

  /// İşaretin kendi ölçeği.
  final double scale;

  static const Color _mark = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFFFFD6DA);

  @override
  void paint(Canvas canvas, Size size) {
    final inset = size.width * margin;
    final side = size.width - inset * 2;
    canvas.save();
    canvas.translate(inset, inset);
    canvas.scale(side / 100);

    if (background) {
      final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 100, 100),
        const Radius.circular(23),
      );
      canvas.drawRRect(
        body,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              BrandColors.gradientTop,
              BrandColors.primary,
              BrandColors.gradientBottom,
            ],
          ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
      );
      canvas.drawRRect(
        body.deflate(1.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white.withValues(alpha: 0.22),
      );
    }

    canvas.translate(50, 50);
    canvas.scale(scale);
    canvas.translate(-50, -50);

    final letterPaint = Paint()
      ..color = _mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // N (x: 13..34, y: 18..48)
    final nPath = Path()
      ..moveTo(14, 47)
      ..lineTo(14, 19)
      ..lineTo(32, 47)
      ..lineTo(32, 19);
    canvas.drawPath(nPath, letterPaint);

    // E (x: 42..58, y: 19..47)
    final ePath = Path()
      ..moveTo(58, 19)
      ..lineTo(43, 19)
      ..lineTo(43, 47)
      ..lineTo(58, 47)
      ..moveTo(43, 33)
      ..lineTo(55, 33);
    canvas.drawPath(ePath, letterPaint);

    // J (x: 68..86, y: 19..47)
    final jPath = Path()
      ..moveTo(68, 19)
      ..lineTo(86, 19)
      ..moveTo(81, 19)
      ..lineTo(81, 38)
      ..arcToPoint(
        const Offset(68, 47),
        radius: const Radius.circular(9.5),
        clockwise: true,
      );
    canvas.drawPath(jPath, letterPaint);

    // Aşağı yönlü beyaz indirme oku (merkezde x=50, y: 55..75)
    final arrowPaint = Paint()
      ..color = _mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final arrowPath = Path()
      ..moveTo(50, 56)
      ..lineTo(50, 74)
      ..moveTo(39, 65)
      ..lineTo(50, 76)
      ..lineTo(61, 65);
    canvas.drawPath(arrowPath, arrowPaint);

    // Alt tepsi çubuğu
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(20, 82, 60, 6.8),
        const Radius.circular(3.4),
      ),
      Paint()..color = _accent,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LogoPainter oldDelegate) =>
      oldDelegate.background != background ||
      oldDelegate.margin != margin ||
      oldDelegate.scale != scale;
}
