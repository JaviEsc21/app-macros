import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Servicio wrapper para ML Kit text recognition.
/// Procesa imágenes y extrae texto plano using on-device OCR.
class MlKitTextService {
  TextRecognizer? _recognizer;

  /// Reconoce texto en la imagen ubicada en [imagePath].
  /// Retorna el texto extraído concatenando las líneas con `\n`.
  Future<String> recognizeTextFromImage(String imagePath) async {
    _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _recognizer!.processImage(inputImage);

    final buffer = StringBuffer();
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        buffer.writeln(line.text);
      }
    }

    return buffer.toString().trim();
  }

  /// Libera los recursos del recognizer.
  void dispose() {
    _recognizer?.close();
    _recognizer = null;
  }
}
