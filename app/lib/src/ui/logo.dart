import 'package:flutter/material.dart';

/// NJ Downloader Manager markası için ana renkler.
class BrandColors {
  const BrandColors._();

  static const Color primary = Color(0xFFD92335);
  static const Color gradientTop = Color(0xFFE52D40);
  static const Color gradientBottom = Color(0xFF9E1322);
  static const Color darkSurface = Color(0xFF161114);
  static const Color accentLight = Color(0xFFFFD6DA);
}

/// Uygulama logosu. İkonlar da aynı çizimden üretilir (`tool/generate_icons_test.dart`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'NJ Downloader Manager logosu',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: LogoPainter()),
      ),
    );
  }
}

/// Kırmızı zemin üzerinde özgün geometrik **NJ** monogramı ve J gövdesinden
/// aşağı inen indirme oku. Çizim 100x100 tuvalde tanımlıdır; 16px gibi küçük
/// boyutlarda da net boşluk ve kalın hatlarla okunabilir.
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
          ..color = Colors.white.withValues(alpha: 0.2),
      );
    }

    canvas.translate(50, 50);
    canvas.scale(scale);
    canvas.translate(-50, -50);

    final strokePaint = Paint()
      ..color = _mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // N monogramı (sol): x=16..42 arası, sağda J/ok için geniş boşluk bırakır.
    final nPath = Path()
      ..moveTo(16, 65)
      ..lineTo(16, 25)
      ..lineTo(42, 65)
      ..lineTo(42, 25);
    canvas.drawPath(nPath, strokePaint);

    // J monogramı (sağ) + aşağı yönlü indirme oku:
    // J'nin sağ gövdesi x=76'dan aşağı iner, sola kavis yaparak x=61'de
    // keskin bir indirme oku başıyla birleşir.
    final jBody = Path()
      ..moveTo(61, 25)
      ..lineTo(83, 25)
      ..moveTo(74, 25)
      ..lineTo(74, 52)
      ..arcToPoint(
        const Offset(60, 65),
        radius: const Radius.circular(13.5),
        clockwise: true,
      );
    canvas.drawPath(jBody, strokePaint);

    // Aşağı yönlü indirme oku (J'nin ucundan net olarak aşağı işaret eder)
    final arrowStem = Path()
      ..moveTo(60, 44)
      ..lineTo(60, 66);
    canvas.drawPath(
      arrowStem,
      Paint()
        ..color = _mark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.8
        ..strokeCap = StrokeCap.round,
    );

    final arrowHead = Path()
      ..moveTo(52, 57)
      ..lineTo(60, 67)
      ..lineTo(68, 57);
    canvas.drawPath(arrowHead, strokePaint);

    // Alt indirme çizgisi (tepsi)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(16, 77, 68, 7),
        const Radius.circular(3.5),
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
