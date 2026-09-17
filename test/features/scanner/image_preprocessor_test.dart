import 'dart:io';

import 'package:app_macros/features/scanner/data/image_preprocessor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('preproc_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// Crea un JPEG gris de [w]×[h]. (Nota: `encodeJpg` de image 4.x descarta
  /// el EXIF; el test de orientación inyecta EXIF aparte con `injectJpgExif`.)
  File writeJpeg(int w, int h) {
    final image = img.Image(width: w, height: h);
    img.fill(image, color: img.ColorRgb8(200, 200, 200));
    final file = File('${tempDir.path}/src_${w}x$h.jpg');
    file.writeAsBytesSync(img.encodeJpg(image, quality: 90));
    return file;
  }

  test('recorta al centro y redimensiona al lado mayor objetivo', () async {
    final src = writeJpeg(400, 300);
    const preprocessor = ImagePreprocessor(targetLongestSide: 200);

    final result = await preprocessor.prepare(src.path);

    // 400x300 → crop 85% → 340x255 → escala tales que el mayor da 200 → 200x150.
    expect(result.file.existsSync(), isTrue);
    expect(result.width, 200);
    expect(result.height, 150);
    expect(result.wasResized, isTrue);
    expect(result.wasRotated, isFalse);

    final decoded = img.decodeImage(result.file.readAsBytesSync());
    expect(decoded, isNotNull);
    expect(decoded!.width, 200);
    expect(decoded.height, 150);
  });

  test('aplica orientación EXIF 6 (300x200 → 170x255 vertical)', () async {
    // `encodeJpg` descarta el EXIF, así que lo inyectamos a posteriori
    // (igual que hace la cámara del móvil con sus fotos 4000x3000).
    final base = img.Image(width: 300, height: 200);
    img.fill(base, color: img.ColorRgb8(200, 200, 200));
    final exif = img.ExifData();
    exif.imageIfd.orientation = 6;
    final withExif = img.injectJpgExif(img.encodeJpg(base, quality: 90), exif);
    expect(withExif, isNotNull);
    final src = File('${tempDir.path}/src_orient6.jpg');
    src.writeAsBytesSync(withExif!);
    // Lado mayor del crop (255x170) → 255, sin redimensionar.
    const preprocessor = ImagePreprocessor(targetLongestSide: 255);

    final result = await preprocessor.prepare(src.path);

    expect(result.wasRotated, isTrue);
    final decoded = img.decodeImage(result.file.readAsBytesSync())!;
    // `decodeImage` ya rotó la imagen: queda vertical (alto > ancho).
    expect(decoded.height, greaterThan(decoded.width));
    // 300x200 rotado → 200x300, recortado 85% → 170x255.
    expect(decoded.width, 170);
    expect(decoded.height, 255);
  });

  test('imagen sin EXIF no se rota ni redimensiona si ya está en el objetivo',
      () async {
    final src = writeJpeg(200, 200);
    const preprocessor = ImagePreprocessor(targetLongestSide: 170);

    final result = await preprocessor.prepare(src.path);

    expect(result.wasRotated, isFalse);
    expect(result.wasResized, isFalse);
    // Solo crop: 200→170 cuadrado.
    expect(result.width, 170);
    expect(result.height, 170);
  });

  test('archivo no decodificable lanza StateError', () async {
    final bad = File('${tempDir.path}/basura.txt');
    bad.writeAsBytesSync(List<int>.filled(64, 0));

    const preprocessor = ImagePreprocessor();

    expect(
      () => preprocessor.prepare(bad.path),
      throwsA(isA<StateError>()),
    );
  });
}