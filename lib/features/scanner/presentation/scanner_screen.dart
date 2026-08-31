import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../data/food_repository.dart';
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
  const ScannerScreen({
    super.key,
    this.initialMode = ScannerMode.barcode,
  });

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
  final _imagePicker = ImagePicker();

  // ─── Estado ───
  late ScannerMode _mode;
  bool _hasPermission = false;
  bool _isProcessing = false;
  bool _isTorchOn = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
    _checkPermission();
  }

  @override
  void dispose() {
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
    setState(() => _mode = newMode);
  }

  // ─── Toggle flash ─────────────────────────────────────────────

  Future<void> _toggleTorch() async {
    await _scannerController.toggleTorch();
    if (!mounted) return;
    setState(() => _isTorchOn = !_isTorchOn);
  }

  // ─── Flujo OCR ────────────────────────────────────────────────

  Future<void> _pickFromGallery() async {
    if (_isProcessing) return;

    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      preferredCameraDevice: CameraDevice.rear,
    );

    if (picked == null || !mounted) return;

    await _processOcrImage(picked.path);
  }

  Future<void> _processOcrImage(String imagePath) async {
    if (!mounted) return;
    setState(() => _isProcessing = true);

    try {
      // 1. ML Kit OCR
      final rawText = await _mlkitService.recognizeTextFromImage(imagePath);

      if (rawText.trim().isEmpty) {
        if (!mounted) return;
        _showSnackBar('No se detectó texto en la imagen');
        setState(() => _isProcessing = false);
        return;
      }

      // 2. Parser regex
      final parsed = OcrNutritionParser.parse(rawText);

      if (!mounted) return;
      setState(() => _isProcessing = false);

      // 3. Navegar al preview con datos parseados
      if (!parsed.isSavable) {
        _showSnackBar(
          'No se pudo extraer información nutricional suficiente. '
          'Intenta con una imagen más clara de la tabla de valores nutricionales.',
        );
        return;
      }

      _navigateToPreview(parsed: parsed);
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

      _navigateToPreview(food: food);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      _showSnackBar('Error al buscar producto: $e');
    }
  }

  // ─── Navegación ───────────────────────────────────────────────

  void _navigateToPreview({Food? food, OcrParsedNutrition? parsed}) {
    if (food != null) {
      // Barcode:食品 encontrado en OFF/caché
      context.push('/scanner/preview', extra: {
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
      });
    } else if (parsed != null) {
      // OCR: datos parseados
      context.push('/scanner/preview', extra: {
        'parsed': parsed,
        'source': FoodSource.ocr,
      });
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
            child: _ModeToggle(
              mode: _mode,
              onToggle: _toggleMode,
            ),
          ),
        ],
      ),
      body: _hasPermission ? _buildScannerBody(theme) : _buildNoPermission(theme),
      // ─── Bottom bar ───
      bottomNavigationBar:
          _hasPermission ? _buildBottomBar(theme) : null,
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
          child: _FlashButton(
            isTorchOn: _isTorchOn,
            onToggle: _toggleTorch,
          ),
        ),
      ],
    );
  }

  // ─── OCR: vista de cámara con overlay ───

  Widget _buildOcrCameraView(ThemeData theme) {
    return Stack(
      children: [
        // Cámara trasera preview (solo visual, no detecta)
        MobileScanner(
          controller: _scannerController,
          onDetect: (_) {}, // No hacer nada, es solo preview visual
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
              text: 'Encuadra la tabla de información nutricional',
            ),
          ),
        ),
        // Botón flash
        Positioned(
          top: 16,
          right: 16,
          child: _FlashButton(
            isTorchOn: _isTorchOn,
            onToggle: _toggleTorch,
          ),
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
            onTap: _isProcessing ? null : () {},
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
  const _ModeToggle({
    required this.mode,
    required this.onToggle,
  });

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
  const _FlashButton({
    required this.isTorchOn,
    required this.onToggle,
  });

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
