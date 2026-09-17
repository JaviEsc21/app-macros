import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../data/food_repository.dart';
import '../data/image_preprocessor.dart';
import '../data/mlkit_text_service.dart';
import '../data/ocr_nutrition_parser.dart';
import '../data/permission_service.dart';
import '../domain/ocr_parsed_nutrition.dart';
import '../domain/scanner_mode.dart';
import 'scanner_overlay_painter.dart';

/// Pantalla principal del escáner.
/// Modo OCR: seleccionar imagen de galería → ML Kit → parser → preview.
/// Modo Barcode: escanear código de barras → OFF/Supabase → preview.
class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key, this.initialMode = ScannerMode.barcode});

  /// Modo de escaneo con el que se abre la pantalla (OCR o código de barras).
  final ScannerMode initialMode;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  // ─── Controllers ───
  late final MobileScannerController _scannerController;
  final _permissionService = PermissionService();
  final _mlkitService = MlKitTextService();
  final _imagePreprocessor = const ImagePreprocessor();
  final _imagePicker = ImagePicker();

  // ─── Estado ───
  late ScannerMode _mode;
  bool _hasPermission = false;
  bool _isProcessing = false;
  bool _isTorchOn = false;

  // Cámara en vivo del modo OCR (escaneo automático).
  CameraController? _ocrCameraController;
  bool _isInitializingOcrCamera = false;
  bool _ocrAutoScanRunning = false;
  AppLifecycleListener? _lifecycleListener;

  /// Pausa entre fotogramas del escaneo automático mientras se analiza.
  static const int _ocrAutoScanIdleMs = 900;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );

    // Cámara en vivo solo en modo OCR; proceso se detiene en segundo plano.
    _lifecycleListener = AppLifecycleListener(
      onHide: _stopOcrAutoScan,
      onPause: _stopOcrAutoScan,
      onResume: () {
        if (_mode != ScannerMode.ocr) return;
        if (!(_ocrCameraController?.value.isInitialized ?? false)) {
          unawaited(_initOcrCamera());
        } else {
          _startOcrAutoScan();
        }
      },
    );

    _checkPermission();
    if (_mode == ScannerMode.ocr) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initOcrCamera());
    }
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _ocrAutoScanRunning = false;
    _ocrCameraController?.dispose();
    _ocrCameraController = null;
    _scannerController.dispose();
    _mlkitService.dispose();
    super.dispose();
  }

  // ─── Permisos ──────────────────────────────────────────────────

  Future<void> _checkPermission() async {
    final granted = await _permissionService.isCameraPermissionGranted();
    if (!mounted) return;
    setState(() => _hasPermission = granted);
  }

  Future<void> _requestPermission() async {
    final granted = await _permissionService.requestCameraPermission();
    if (!mounted) return;
    setState(() => _hasPermission = granted);

    if (!granted) {
      _showSnackBar('Permiso de cámara necesario para escanear');
    }
  }

  // ─── Toggle modo ──────────────────────────────────────────────

  void _toggleMode(ScannerMode newMode) {
    if (newMode == _mode) return;
    final leavingOcr = _mode == ScannerMode.ocr;
    setState(() => _mode = newMode);
    if (leavingOcr) {
      // Liberar la cámara en vivo antes de que CameraX (mobile_scanner) la
      // reclame para el modo barcode.
      _disposeOcrCamera();
    }
    if (newMode == ScannerMode.ocr) {
      unawaited(_initOcrCamera());
    }
  }

  // ─── Toggle flash ─────────────────────────────────────────────

  Future<void> _toggleTorch() async {
    if (_mode == ScannerMode.ocr) {
      final cam = _ocrCameraController;
      if (cam == null || !cam.value.isInitialized) {
        _showSnackBar('La cámara aún no está lista');
        return;
      }
      try {
        await cam.setFlashMode(_isTorchOn ? FlashMode.off : FlashMode.torch);
        if (!mounted) return;
        setState(() => _isTorchOn = !_isTorchOn);
      } catch (e) {
        debugPrint('[scanner] torch OCR falló: $e');
        _showSnackBar('El flash no está disponible en este dispositivo');
      }
      return;
    }

    try {
      await _scannerController.toggleTorch();
      if (!mounted) return;
      setState(() => _isTorchOn = !_isTorchOn);
    } catch (e) {
      debugPrint('[scanner] torch barcode falló: $e');
    }
  }

  // ─── Flujo OCR ────────────────────────────────────────────────

  // ─── Cámara en vivo del modo OCR ────────────────────────────────

  /// Inicializa la cámara trasera para el escaneo AUTOMÁTICO del modo OCR.
  ///
  /// El preview en vivo permite detectar y capturar la tabla sin abrir la
  /// cámara del sistema: un bucle toma un fotograma, lo analiza con ML Kit y,
  /// si el parseo es completo y coherente, navega al preview. Si el usuario
  /// deja de enfocar el texto, el siguiente fotograma simplemente no produce
  /// un resultado guardable y el bucle continúa.
  Future<void> _initOcrCamera() async {
    if (_isInitializingOcrCamera) return;
    if (_ocrCameraController?.value.isInitialized ?? false) return;
    _isInitializingOcrCamera = true;
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      _ocrCameraController = controller;
      try {
        await controller.initialize();
      } catch (e) {
        debugPrint('[scanner] init cámara HIGH falló ($e) → reintento MEDIUM');
        await controller.dispose();
        _ocrCameraController = null;
        final retry = CameraController(
          camera,
          ResolutionPreset.medium,
          enableAudio: false,
        );
        _ocrCameraController = retry;
        await retry.initialize();
      }

      if (!mounted) {
        _disposeOcrCamera();
        return;
      }
      setState(() {});
      _startOcrAutoScan();
    } catch (e, st) {
      debugPrint('[scanner] init cámara OCR: ERROR → $e\n$st');
      if (mounted) _showSnackBar('No se pudo iniciar la cámara: $e');
    } finally {
      _isInitializingOcrCamera = false;
    }
  }

  void _disposeOcrCamera() {
    _stopOcrAutoScan();
    final cam = _ocrCameraController;
    _ocrCameraController = null;
    if (cam != null) {
      unawaited(cam.dispose());
    }
  }

  /// Arranca el bucle de escaneo automático (no-op si ya corre o estamos en
  /// otro modo). El bucle se detiene solo al navegar, cambiar de modo o al
  /// pausar la app.
  void _startOcrAutoScan() {
    if (_ocrAutoScanRunning) return;
    if (_mode != ScannerMode.ocr) return;
    _ocrAutoScanRunning = true;
    unawaited(_runOcrAutoScan());
  }

  void _stopOcrAutoScan() => _ocrAutoScanRunning = false;

  Future<void> _runOcrAutoScan() async {
    while (_ocrAutoScanRunning && mounted) {
      final cam = _ocrCameraController;
      if (cam != null && cam.value.isInitialized && !_isProcessing) {
        _isProcessing = true; // Mutex sin setState (evita parpadeos).
        try {
          final picture = await cam.takePicture();
          final parsed = await _processOcrPath(picture.path, silent: true);
          if (!mounted || _mode != ScannerMode.ocr) return;
          if (parsed != null && _isAcceptable(parsed)) {
            _stopOcrAutoScan();
            unawaited(_navigateToPreview(parsed: parsed));
            return;
          }
        } catch (e) {
          // Fotograma no capturable (autofocus/movimiento): se descarta.
          debugPrint('[scanner] auto: fotograma descartado: $e');
        } finally {
          _isProcessing = false;
        }
      }
      if (!_ocrAutoScanRunning) break;
      await Future<void>.delayed(
        const Duration(milliseconds: _ocrAutoScanIdleMs),
      );
    }
  }

  /// Captura manual: un solo fotograma de la cámara en vivo, analizado con
  /// feedback al usuario (a diferencia del modo automático, que es silencioso).
  Future<void> _captureFromCamera() async {
    if (_isProcessing || !mounted) return;
    setState(() => _isProcessing = true);
    _stopOcrAutoScan(); // Pausa el bucle mientras se procesa el fotograma.
    try {
      final cam = _ocrCameraController;
      if (cam == null || !cam.value.isInitialized) {
        _showSnackBar('La cámara aún no está lista');
        return;
      }
      final picture = await cam.takePicture();
      final parsed = await _processOcrPath(picture.path, silent: false);
      if (!mounted) return;
      if (parsed != null && _isAcceptable(parsed)) {
        unawaited(_navigateToPreview(parsed: parsed));
        return; // El resume tras el pop ocurre en _navigateToPreview.
      }
      _showSnackBar(
        'No se pudo detectar la tabla de información nutricional en el '
        'fotograma. Acerca la cámara y llena el encuadre solo con la tabla, '
        'sin reflejos ni sombras.',
      );
    } catch (e, st) {
      debugPrint('[scanner] captura manual: ERROR → $e\n$st');
      if (mounted) _showSnackBar('Error al capturar: $e');
    } finally {
      _isProcessing = false;
      if (mounted && _mode == ScannerMode.ocr) _startOcrAutoScan();
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isProcessing || !mounted) return;
    debugPrint('[scanner] _pickFromGallery: abriendo galería');

    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        preferredCameraDevice: CameraDevice.rear,
      );

      if (picked == null) {
        debugPrint('[scanner] _pickFromGallery: sin imagen seleccionada');
        return;
      }

      debugPrint('[scanner] _pickFromGallery: imagen → ${picked.path}');
      await _processOcrImage(picked.path);
    } catch (e, st) {
      debugPrint('[scanner] _pickFromGallery: ERROR → $e\n$st');
      if (mounted) {
        _showSnackBar('Error al abrir la galería: $e');
      }
    }
  }

  /// Procesa una imagen con ML Kit y retorna el mejor parseo (o null si nada
  /// es guardable y coherente).
  ///
  /// Estrategia de doble intento (§8.14):
  /// 1. `ImagePreprocessor` hornea la orientación EXIF (fotos de cámara suelen
  ///    traer `Orientation=6`, que rompe el OCR), recorta la región central y
  ///    redimensiona a ~2600 px para agrandar el texto de la tabla.
  /// 2. Si el preprocesado falla o no produce un parseo guardable, se reintenta
  ///    con la imagen ORIGINAL (p. ej. capturas de pantalla ya vienen limpias).
  ///
  /// [silent] indica un fotograma del auto-scan: se elimina el fotograma
  /// original para no llenar el caché, EXCEPTO si el parseo fue aceptado
  /// (se conserva para diagnóstico con adb pull).
  Future<OcrParsedNutrition?> _processOcrPath(
    String imagePath, {
    required bool silent,
  }) async {
    final candidates = <String>[];
    String? preprocessedPath;
    try {
      final prepared = await _imagePreprocessor.prepare(imagePath);
      debugPrint(
        '[scanner] preprocesado: ${prepared.width}x${prepared.height} '
        'rot=${prepared.wasRotated} resized=${prepared.wasResized}',
      );
      preprocessedPath = prepared.file.path;
      candidates.add(preprocessedPath);
    } catch (e) {
      debugPrint('[scanner] preprocesado falló: $e → se usa la original');
    }
    candidates.add(imagePath); // Fallback: la imagen original siempre.

    // OCR + parseo: el mejor resultado guardable y coherente gana; si ninguno
    // lo es, se conserva el de más texto reconocido (para el mensaje de error).
    OcrParsedNutrition? best;
    String bestRawText = '';
    for (final candidate in candidates) {
      final recognized = await _mlkitService.recognize(candidate);
      final rawText = recognized.text.trim();
      // Volcar el texto COMPLETO a logcat en fragmentos (debugPrint corta
      // líneas largas): imprescindible para diagnosticar con etiquetas reales.
      debugPrint(
        '[scanner] OCR raw de "$candidate" (${rawText.length} car) — INICIO',
      );
      for (var i = 0; i < rawText.length; i += 700) {
        final end = (i + 700 < rawText.length) ? i + 700 : rawText.length;
        debugPrint('[scanner] OCR raw[$i..$end]: ${rawText.substring(i, end)}');
      }
      debugPrint('[scanner] OCR raw — FIN');

      // Parseo por GEOMETRÍA (reconstruye filas de la tabla) con el camino
      // plano (regex) como respaldo. Ver §8.14.
      final lines = MlKitTextService.toLines(recognized);
      final parsed = lines.isEmpty
          ? OcrNutritionParser.parse(rawText)
          : OcrNutritionParser.parseLines(lines);
      debugPrint(
        '[scanner] parsed: kcal=${parsed.caloriesKcal} '
        'p=${parsed.proteinG} c=${parsed.carbsG} f=${parsed.fatG} '
        'fiber=${parsed.fiberG} sugar=${parsed.sugarG} '
        'sodio=${parsed.sodiumMg} savable=${parsed.isSavable} '
        '(líneas geométricas: ${lines.length})',
      );

      if (_isAcceptable(parsed)) {
        best = parsed;
        break;
      }
      if (rawText.length > bestRawText.length) {
        bestRawText = rawText;
        best = parsed;
      }
    }

    // Limpieza de temporales (relevante con fotogramas cada ~2 s en el
    // auto-scan). En modo manual/galería se conserva la imagen del usuario.
    // En auto-scan se conserva además el fotograma ACEPTADO (parseo completo)
    // para poder inspeccionar su geometría a posteriori vía adb pull.
    final keepForDiagnostics = silent && best != null && best.isSavable;
    if (preprocessedPath != null && !keepForDiagnostics) {
      try {
        File(preprocessedPath).delete();
      } catch (_) {}
    }
    if (silent && imagePath != preprocessedPath && !keepForDiagnostics) {
      try {
        File(imagePath).delete();
      } catch (_) {}
    }
    if (keepForDiagnostics) {
      debugPrint('[scanner] DIAG: fotograma aceptado conservado');
    }

    return best;
  }

  /// Un parseo es aceptable si la tabla parece COMPLETA (regla isSavable) y
  /// la energía es físicamente coherente (>0): protege el auto-scan de
  /// resultados basura tipo kcal=0.0 por celdas mal fusionadas (§8.14).
  bool _isAcceptable(OcrParsedNutrition? parsed) {
    return parsed != null && parsed.isSavable && (parsed.caloriesKcal ?? 0) > 0;
  }

  Future<void> _processOcrImage(String imagePath) async {
    if (!mounted) return;
    setState(() => _isProcessing = true);

    try {
      final parsed = await _processOcrPath(imagePath, silent: false);
      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (!_isAcceptable(parsed)) {
        _showSnackBar(
          'No se pudo detectar la tabla de información nutricional en la foto. '
          'Acerca la cámara y llena el encuadre solo con la tabla, sin '
          'reflejos ni sombras, e intenta de nuevo.',
        );
        return;
      }

      await _navigateToPreview(parsed: parsed!);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      _showSnackBar('Error al procesar la imagen: $e');
    }
  }

  // ─── Flujo Barcode ────────────────────────────────────────────

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    if (_isProcessing) return;
    if (_mode != ScannerMode.barcode) return;

    final barcode = capture.barcodes.firstOrNull?.rawValue;
    if (barcode == null || barcode.isEmpty) return;

    if (!mounted) return;
    setState(() => _isProcessing = true);

    try {
      final foodRepository = _getFoodRepository();
      final food = await foodRepository.getFoodByBarcode(barcode);

      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (food == null) {
        _showSnackBar('Producto no encontrado: $barcode');
        return;
      }

      unawaited(_navigateToPreview(food: food));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      _showSnackBar('Error al buscar producto: $e');
    }
  }

  // ─── Navegación ───────────────────────────────────────────────

  /// El modo Barcode detecta el código automáticamente (sin botón). Este aviso
  /// evita el "no hace nada" al tocar el botón central "Escanear" desde
  /// Alimentos (§8.13, mejora pendiente M2).
  void _onBarcodeHelpTap() {
    _showSnackBar(
      'Apunta al código de barras del producto: el escáner lo detecta '
      'automáticamente. Para leer una tabla nutricional usa el modo OCR.',
    );
  }

  Future<void> _navigateToPreview({
    Food? food,
    OcrParsedNutrition? parsed,
  }) async {
    if (food != null) {
      // Barcode: producto encontrado en OFF/caché
      await context.push(
        '/scanner/preview',
        extra: {
          'parsed': OcrParsedNutrition(
            name: food.name,
            brand: food.brand,
            caloriesKcal: food.caloriesKcal,
            proteinG: food.proteinG,
            carbsG: food.carbsG,
            fatG: food.fatG,
            fiberG: food.fiberG,
            sugarG: food.sugarG,
            sodiumMg: food.sodiumMg,
            servingSizeG: food.servingSizeG,
          ),
          'source': food.source,
          'existingFood': food,
        },
      );
    } else if (parsed != null) {
      // OCR: datos parseados
      await context.push(
        '/scanner/preview',
        extra: {'parsed': parsed, 'source': FoodSource.ocr},
      );
    }

    // Al volver del preview, si seguimos en modo OCR, reanudar el escaneo
    // automático para el siguiente producto.
    if (mounted && _mode == ScannerMode.ocr) {
      _startOcrAutoScan();
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────

  FoodRepository _getFoodRepository() {
    // En producción esto vendría de un provider de Riverpod.
    // Por ahora se crea directamente usando el Supabase client global.
    final supabase = Supabase.instance.client;
    return FoodRepository(supabase: supabase);
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.black,
      // ─── AppBar ───
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Escanear'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          // Toggle modo OCR / Barcode
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _ModeToggle(mode: _mode, onToggle: _toggleMode),
          ),
        ],
      ),
      body: _hasPermission
          ? _buildScannerBody(theme)
          : _buildNoPermission(theme),
      // ─── Bottom bar ───
      bottomNavigationBar: _hasPermission ? _buildBottomBar(theme) : null,
    );
  }

  Widget _buildScannerBody(ThemeData theme) {
    return Column(
      children: [
        // ─── Camera / Scanner area ───
        Expanded(
          child: _mode == ScannerMode.barcode
              ? _buildBarcodeScanner()
              : _buildOcrCameraView(theme),
        ),

        // ─── Indicador de progreso ───
        if (_isProcessing)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            color: Colors.black,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.neonCyan,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  _mode == ScannerMode.ocr
                      ? 'Procesando imagen...'
                      : 'Buscando producto...',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ─── Barcode scanner con MobileScanner ───

  Widget _buildBarcodeScanner() {
    return Stack(
      children: [
        MobileScanner(
          controller: _scannerController,
          onDetect: _onBarcodeDetected,
        ),
        // Overlay de guía
        CustomPaint(
          size: Size.infinite,
          painter: ScannerOverlayPainter(
            scanArea: _getScanArea(),
            cornerLength: 30,
            strokeWidth: 3,
            overlayColor: Colors.black54,
            cornerColor: AppColors.neonCyan,
          ),
        ),
        // Texto guía
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.22,
          left: 0,
          right: 0,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: ScannerGuideText(
              text: 'Apunta al código de barras del producto',
            ),
          ),
        ),
        // Botón flash
        Positioned(
          top: 16,
          right: 16,
          child: _FlashButton(isTorchOn: _isTorchOn, onToggle: _toggleTorch),
        ),
      ],
    );
  }

  // ─── OCR: vista de cámara en vivo con auto-detección ───

  Widget _buildOcrCameraView(ThemeData theme) {
    final cam = _ocrCameraController;
    final isReady = cam != null && cam.value.isInitialized;

    return Stack(
      children: [
        // Cámara en vivo REAL: cada fotograma se analiza automáticamente con
        // ML Kit; cuando la tabla se detecta completa, se navega al preview
        // sin tocar ningún botón (el botón Capturar queda como respaldo).
        Positioned.fill(
          child: isReady
              ? CameraPreview(cam)
              : const ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.neonCyan,
                    ),
                  ),
                ),
        ),
        // Overlay de guía
        CustomPaint(
          size: Size.infinite,
          painter: ScannerOverlayPainter(
            scanArea: _getScanArea(),
            cornerLength: 30,
            strokeWidth: 3,
            overlayColor: Colors.black54,
            cornerColor: AppColors.neonCyan,
          ),
        ),
        // Texto guía
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.22,
          left: 0,
          right: 0,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: ScannerGuideText(
              text:
                  'Apoya el teléfono: la tabla se detecta y captura sola. '
                  'Llena el encuadre solo con la tabla, sin reflejos.',
            ),
          ),
        ),
        // Botón flash
        Positioned(
          top: 16,
          right: 16,
          child: _FlashButton(isTorchOn: _isTorchOn, onToggle: _toggleTorch),
        ),
      ],
    );
  }

  // ─── Sin permiso ───

  Widget _buildNoPermission(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              size: 72,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 20),
            Text(
              'Se necesita acceso a la cámara',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Para escanear códigos de barras y tablas de información nutricional, '
              'otorga el permiso de cámara.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white54,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _requestPermission,
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text('Conceder permiso'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => _permissionService.openAppSettings(),
              child: const Text('Abrir configuración'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Bottom bar ───

  Widget _buildBottomBar(ThemeData theme) {
    final bool isOcrMode = _mode == ScannerMode.ocr;

    return Container(
      color: Colors.black,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom + 12,
        top: 12,
        left: 24,
        right: 24,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Botón galería (solo visible en modo OCR)
          if (isOcrMode)
            _BottomActionButton(
              icon: Icons.photo_library_rounded,
              label: 'Galería',
              onTap: _isProcessing ? null : _pickFromGallery,
            )
          else
            const SizedBox(width: 64),

          // Botón capturar / verificar (centro)
          _BottomActionButton(
            icon: isOcrMode
                ? Icons.camera_rounded
                : Icons.qr_code_scanner_rounded,
            label: isOcrMode ? 'Capturar' : 'Escanear',
            onTap: _isProcessing
                ? null
                : (isOcrMode ? _captureFromCamera : _onBarcodeHelpTap),
            isPrimary: true,
          ),

          // Espacio simétrico
          const SizedBox(width: 64),
        ],
      ),
    );
  }

  // ─── Helpers de cálculo ───

  Rect _getScanArea() {
    final size = MediaQuery.of(context).size;
    final scanWidth = size.width * 0.82;
    final scanHeight = _mode == ScannerMode.barcode
        ? scanWidth * 0.6
        : scanWidth * 1.2; // Más alto para tabla nutricional
    final left = (size.width - scanWidth) / 2;
    final top = (size.height - scanHeight) / 2.5;
    return Rect.fromLTWH(left, top, scanWidth, scanHeight);
  }
}

// ═══════════════════════════════════════════════════════════════════
// Widgets auxiliares privados
// ═══════════════════════════════════════════════════════════════════

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onToggle});

  final ScannerMode mode;
  final ValueChanged<ScannerMode> onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeChip(
            label: 'Barcode',
            icon: Icons.qr_code_scanner_rounded,
            isSelected: mode == ScannerMode.barcode,
            onTap: () => onToggle(ScannerMode.barcode),
          ),
          _ModeChip(
            label: 'OCR',
            icon: Icons.text_fields_rounded,
            isSelected: mode == ScannerMode.ocr,
            onTap: () => onToggle(ScannerMode.ocr),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.neonCyan.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.neonCyan : Colors.white54,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.neonCyan : Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlashButton extends StatelessWidget {
  const _FlashButton({required this.isTorchOn, required this.onToggle});

  final bool isTorchOn;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: Icon(
          isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
          color: isTorchOn ? AppColors.neonAmber : Colors.white54,
          size: 22,
        ),
      ),
    );
  }
}

class _BottomActionButton extends StatelessWidget {
  const _BottomActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isPrimary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = isPrimary ? AppColors.neonCyan : Colors.white70;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPrimary
                    ? AppColors.neonCyan.withValues(alpha: 0.15)
                    : Colors.white.withValues(alpha: 0.1),
                border: Border.all(
                  color: isPrimary
                      ? AppColors.neonCyan.withValues(alpha: 0.4)
                      : Colors.white.withValues(alpha: 0.2),
                  width: 1.5,
                ),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
