import 'package:flutter/material.dart';

/// CustomPainter que dibuja un overlay semitransparente sobre la cámara,
/// con un rectángulo de escaneo visible y ángulos en las esquinas.
class ScannerOverlayPainter extends CustomPainter {
  ScannerOverlayPainter({
    required this.scanArea,
    required this.cornerLength,
    required this.strokeWidth,
    required this.overlayColor,
    required this.cornerColor,
  });

  /// Rectángulo del área de escaneo en coordenadas del canvas.
  final Rect scanArea;

  /// Longitud de los ángulos de las esquinas.
  final double cornerLength;

  /// Grosor del trazo de las esquinas.
  final double strokeWidth;

  /// Color de la capa semitransparente fuera del área.
  final Color overlayColor;

  /// Color de los ángulos de las esquinas.
  final Color cornerColor;

  @override
  void paint(Canvas canvas, Size size) {
    // ─── Overlay oscuro semitransparente ───
    final overlayPaint = Paint()..color = overlayColor;

    // Recorte: todo el canvas excepto el scanArea
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRect(scanArea)
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(path, overlayPaint);

    // ─── Ángulos de las esquinas ───
    final cornerPaint = Paint()
      ..color = cornerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final left = scanArea.left;
    final top = scanArea.top;
    final right = scanArea.right;
    final bottom = scanArea.bottom;
    final len = cornerLength;

    // Esquina superior izquierda
    canvas.drawLine(Offset(left, top), Offset(left + len, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left, top + len), cornerPaint);

    // Esquina superior derecha
    canvas.drawLine(Offset(right, top), Offset(right - len, top), cornerPaint);
    canvas.drawLine(Offset(right, top), Offset(right, top + len), cornerPaint);

    // Esquina inferior izquierda
    canvas.drawLine(
        Offset(left, bottom), Offset(left + len, bottom), cornerPaint);
    canvas.drawLine(
        Offset(left, bottom), Offset(left, bottom - len), cornerPaint);

    // Esquina inferior derecha
    canvas.drawLine(
        Offset(right, bottom), Offset(right - len, bottom), cornerPaint);
    canvas.drawLine(
        Offset(right, bottom), Offset(right, bottom - len), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant ScannerOverlayPainter oldDelegate) {
    return scanArea != oldDelegate.scanArea ||
        cornerLength != oldDelegate.cornerLength ||
        strokeWidth != oldDelegate.strokeWidth ||
        overlayColor != oldDelegate.overlayColor ||
        cornerColor != oldDelegate.cornerColor;
  }
}

/// Widget que dibuja el texto guía debajo del área de escaneo.
class ScannerGuideText extends StatelessWidget {
  const ScannerGuideText({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.3,
      ),
      textAlign: TextAlign.center,
    );
  }
}
