import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_theme.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'mission_utils.dart';

enum BarcodeScanOutcome { registered, wrong, progress, complete }

/// State machine for a barcode mission.
///
/// When no barcode is configured, the first scan registers a candidate for
/// this mission only. It does not complete the mission: the same barcode must
/// then be scanned [requiredScans] times to prove it is actually available.
class BarcodeSession {
  final int requiredScans;
  String? targetBarcode;
  int scanCount = 0;

  BarcodeSession({required int requiredScans, String? targetBarcode})
      : requiredScans = requiredScans < 1 ? 1 : requiredScans,
        targetBarcode = (targetBarcode != null && targetBarcode.trim().isNotEmpty)
            ? targetBarcode.trim()
            : null;

  bool get isRegistering => targetBarcode == null;

  BarcodeScanOutcome scan(String code) {
    if (isRegistering) {
      targetBarcode = code;
      scanCount = 0;
      return BarcodeScanOutcome.registered;
    }
    if (code != targetBarcode) return BarcodeScanOutcome.wrong;
    scanCount++;
    if (scanCount >= requiredScans) return BarcodeScanOutcome.complete;
    return BarcodeScanOutcome.progress;
  }
}

class BarcodeMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;
  final String? registeredBarcode; // Pass from alarm settings
  final String? missionData; // Alarm.missionData JSON, per-alarm config
  final ValueChanged<String>? onBarcodeRegistered;

  /// Called when a scanned barcode is not the registered one (#20, #255).
  final VoidCallback? onAttemptFailed;

  const BarcodeMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
    this.registeredBarcode,
    this.missionData,
    this.onBarcodeRegistered,
    this.onAttemptFailed,
  }) : super(key: key);

  @override
  State<BarcodeMission> createState() => _BarcodeMissionState();
}

class _BarcodeMissionState extends State<BarcodeMission> {
  MobileScannerController? _controller;
  late BarcodeSession _session;
  String? _scannedBarcode;
  bool _isScanning = true;
  bool _showSuccess = false;
  bool _showError = false;
  bool _completed = false;

  bool get _isRegistrationMode => _session.isRegistering;
  String? get _targetBarcode => _session.targetBarcode;
  int get _scanCount => _session.scanCount;
  int get _requiredScans => _session.requiredScans;

  @override
  void initState() {
    super.initState();
    final registered = widget.registeredBarcode;
    final target = (registered != null && registered.trim().isNotEmpty)
        ? registered.trim()
        : barcodeFromMissionData(widget.missionData);
    _session = BarcodeSession(
      requiredScans: clampMissionDifficulty(widget.difficulty),
      targetBarcode: target,
    );
    _initScanner();
  }
  
  Future<void> _initScanner() async {
    // Request camera permission lazily, when a barcode mission actually starts,
    // rather than prompting every user at app launch (#140).
    try {
      await Permission.camera.request();
    } catch (_) {
      // Permission channel unavailable (e.g. in tests); initialise the scanner
      // anyway so mobile_scanner can surface any camera error itself.
    }
    if (!mounted) return;
    setState(() {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
        torchEnabled: false,
      );
    });
  }
  
  void _completeMission() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (!_isScanning || _completed) return;

    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code == null || code.isEmpty) continue;

      final outcome = _session.scan(code);

      switch (outcome) {
        case BarcodeScanOutcome.registered:
          // Remember the newly-registered target on the alarm so this
          // per-alarm barcode is required next time (#70).
          widget.onBarcodeRegistered?.call(code);
          setState(() {
            _scannedBarcode = code;
            _isScanning = false;
            _showError = false;
            _showSuccess = false;
          });
          Future.delayed(const Duration(milliseconds: 800), () {
            if (!mounted) return;
            setState(() {
              _scannedBarcode = null;
              _isScanning = true;
            });
          });
          break;

        case BarcodeScanOutcome.wrong:
          setState(() {
            _scannedBarcode = code;
            _isScanning = false;
            _showError = true;
          });
          widget.onAttemptFailed?.call();
          Future.delayed(const Duration(milliseconds: 500), () {
            if (!mounted) return;
            setState(() {
              _showError = false;
              _scannedBarcode = null;
              _isScanning = true;
            });
          });
          break;

        case BarcodeScanOutcome.progress:
          setState(() {
            _scannedBarcode = code;
            _isScanning = false;
          });
          Future.delayed(const Duration(milliseconds: 600), () {
            if (!mounted) return;
            setState(() {
              _scannedBarcode = null;
              _isScanning = true;
            });
          });
          break;

        case BarcodeScanOutcome.complete:
          setState(() {
            _scannedBarcode = code;
            _isScanning = false;
            _showSuccess = true;
          });
          Future.delayed(const Duration(milliseconds: 500), () {
            _completeMission();
          });
          break;
      }
      break;
    }
  }
  
  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Text(
                    _isRegistrationMode ? '📷 Register Barcode' : '📷 Scan Barcode',
                    style: const TextStyle(
                      color: AppColors.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  
                  const SizedBox(height: 8),
                  
                  Text(
                    _isRegistrationMode 
                        ? 'Scan a barcode to use for this mission, then scan it again to confirm'
                        : 'Scan the registered barcode to dismiss',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            
            // Camera preview
            Expanded(
              child: Stack(
                children: [
                  // Camera
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      margin: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: _showSuccess
                              ? AppColors.success
                              : _showError
                                  ? AppColors.error
                                  : AppColors.primary,
                          width: 3,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(21),
                        child: _controller != null
                            ? MobileScanner(
                                controller: _controller!,
                                onDetect: _onBarcodeDetected,
                              )
                            : const Center(
                                child: CircularProgressIndicator(),
                              ),
                      ),
                    ),
                  ),
                  
                  // Scanning overlay
                  if (_isScanning)
                    Positioned.fill(
                      child: Container(
                        margin: const EdgeInsets.all(16),
                        child: Center(
                          child: Container(
                            width: 250,
                            height: 150,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.primary,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          )
                              .animate(
                                onPlay: (controller) => controller.repeat(),
                              )
                              .shimmer(duration: 2000.ms),
                        ),
                      ),
                    ),
                  
                  // Success overlay
                  if (_showSuccess)
                    Positioned.fill(
                      child: Container(
                        margin: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.check_circle,
                            color: AppColors.success,
                            size: 100,
                          ),
                        ),
                      )
                          .animate()
                          .fadeIn(),
                    ),
                  
                  // Error overlay
                  if (_showError)
                    Positioned.fill(
                      child: Container(
                        margin: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.close,
                                color: AppColors.error,
                                size: 80,
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Wrong barcode!',
                                style: TextStyle(
                                  color: AppColors.onSurface,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Scan the registered barcode',
                                style: TextStyle(
                                  color: AppColors.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                          .animate()
                          .shake(duration: 500.ms),
                    ),
                ],
              ),
            ),
            
            // Footer info
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  if (_scannedBarcode != null && !_showSuccess)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.qr_code,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Scanned: $_scannedBarcode',
                              style: const TextStyle(
                                color: AppColors.onSurface,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  
                  if (_targetBarcode != null && !_isRegistrationMode) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Difficulty ${widget.difficulty} — scans $_scanCount/$_requiredScans',
                      style: TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  
                  const SizedBox(height: 16),
                  
                  // Torch toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: () => _controller?.toggleTorch(),
                        icon: const Icon(Icons.flashlight_on),
                        color: AppColors.primary,
                        iconSize: 32,
                      ),
                      const SizedBox(width: 24),
                      IconButton(
                        onPressed: () => _controller?.switchCamera(),
                        icon: const Icon(Icons.cameraswitch),
                        color: AppColors.primary,
                        iconSize: 32,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
