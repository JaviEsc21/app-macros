import 'dart:io';

import 'package:image/image.dart' as img;

/// Resultado del preprocesado de una imagen.
class PreprocessedImage {
  const PreprocessedImage({
    required this.file,
    required this.width,
    required this.height,
    required this.wasRotated,
    required this.wasResized,
  });

  /// Archivo JPEG listo para ML Kit.
  final File file;

  /// Dimensiones finales (ya con orientación aplicada).
  final int width;
  final int height;

  /// `true` si la imagen tenía orientación EXIF distinta de 1 y se aplicó.
  final bool wasRotated;

  /// `true` si fue redimensionada al lado mayor objetivo.
  final bool wasResized;
}

/// Preprocesa imágenes antes de pasarlas a ML Kit para mejorar la tasa de
/// reconocimiento en fotos reales de cámaras de móvil:
///
/// 1. **Aplica orientación EXIF**: las fotos de cámara suelen venir con una
///    etiqueta EXIF `Orientation` (p. ej. 6 = rotar 90°). Si ML Kit recibe el
///    buffer crudo sin rotar, reconoce solo fragmentos sueltos. Aquí la
///    orientación se "hornea" en los píxeles (ver §8.14).
/// 2. **Recorta la región central**: la zona donde el usuario encuadra la
///    tabla nutricional (guía del overlay del escáner). Elimina bordes sin
///    información y agranda el texto relativo al encuadre.
/// 3. **Redimensiona al [targetLongestSide]**: ML Kit funciona mejor en el
///    rango ~1280–3200 px; fotos de 12 MP (4000 px) se escalan a su punto
///    dulce y las recortadas pequeñas se amplían (más píxeles por carácter).
class ImagePreprocessor {
  const ImagePreprocessor({
    this.cropFraction = 0.85,
    this.targetLongestSide = 2600,
    this.outputDirectory,
  });

  /// Fracción central que se conserva tras el recorte (0.85 = 85%).
  final double cropFraction;

  /// Lado mayor objetivo tras redimensionar, en píxeles.
  final int targetLongestSide;

  /// Directorio de salida del JPEG preprocesado. Si es `null`, se escribe
  /// junto al archivo original (carpeta de caché de imagen de la app).
  final String? outputDirectory;

  /// Prepara [sourcePath] para ML Kit y retorna el archivo resultante.
  ///
  /// Lanza `StateError` si la imagen no se puede decodificar.
  Future<PreprocessedImage> prepare(String sourcePath) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw StateError('Imagen no decodificable: $sourcePath');
    }

    // 1. Orientación EXIF: `decodeImage` de image 4.x ya hornea la
    //    orientación en los píxeles (un JPEG 300x200 con Orientation=6 se
    //    decodifica como 200x300 ya rotada), por lo que `bakeOrientation`
    //    es un no-op de seguridad. Detectamos aquí si el archivo original
    //    requería rotación, para reportarlo.
    final exifOrientation = img.decodeJpgExif(bytes)?.imageIfd.orientation;
    final wasRotated = exifOrientation != null && exifOrientation != 1;
    var image = img.bakeOrientation(decoded);

    // 2. Recorte central.
    final cropW = (image.width * cropFraction).round();
    final cropH = (image.height * cropFraction).round();
    final left = ((image.width - cropW) / 2).round();
    final top = ((image.height - cropH) / 2).round();
    if (cropW < image.width || cropH < image.height) {
      image = img.copyCrop(
        image,
        x: left,
        y: top,
        width: cropW,
        height: cropH,
      );
    }

    // 3. Redimensionar al lado mayor objetivo (agranda texto pequeño).
    var wasResized = false;
    final longest = image.width > image.height ? image.width : image.height;
    if (longest != targetLongestSide) {
      final scale = targetLongestSide / longest;
      image = img.copyResize(
        image,
        width: (image.width * scale).round(),
        height: (image.height * scale).round(),
      );
      wasResized = true;
    }

    final outDir = outputDirectory ?? source.parent.path;
    final out = File(
      '$outDir${Platform.pathSeparator}ocr_preprocessed_'
      '${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await out.writeAsBytes(img.encodeJpg(image, quality: 90));

    return PreprocessedImage(
      file: out,
      width: image.width,
      height: image.height,
      wasRotated: wasRotated,
      wasResized: wasResized,
    );
  }
}