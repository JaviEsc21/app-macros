import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_nutrition_parser.dart';

/// Servicio wrapper para ML Kit text recognition.
/// Procesa imágenes y extrae texto plano using on-device OCR.
class MlKitTextService {
  TextRecognizer? _recognizer;

  /// Reconoce texto en la imagen ubicada en [imagePath] y retorna el objeto
  /// con geometría ([RecognizedText]) para reconstruir filas de tabla.
  Future<RecognizedText> recognize(String imagePath) async {
    _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    final inputImage = InputImage.fromFilePath(imagePath);
    return _recognizer!.processImage(inputImage);
  }

  /// Reconoce texto en la imagen ubicada en [imagePath].
  /// Retorna el texto extraído concatenando las líneas con `\n`.
  Future<String> recognizeTextFromImage(String imagePath) async {
    final recognizedText = await recognize(imagePath);
    final buffer = StringBuffer();
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        buffer.writeln(line.text);
      }
    }
    return buffer.toString().trim();
  }

  /// Convierte un [RecognizedText] en celdas con geometría para el parser.
  static List<OcrTextLine> toLines(RecognizedText recognizedText) {
    final lines = <OcrTextLine>[];
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        lines.add(
          OcrTextLine(
            text: line.text,
            top: line.boundingBox.top,
            left: line.boundingBox.left,
            bottom: line.boundingBox.bottom,
          ),
        );
      }
    }
    return lines;
  }

  /// Libera los recursos del recognizer.
  void dispose() {
    _recognizer?.close();
    _recognizer = null;
  }
}