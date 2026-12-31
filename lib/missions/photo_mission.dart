import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_theme.dart';
import 'mission_utils.dart';

/// Picks the front (selfie) camera by lens direction, not list position.
CameraDescription selectPreferredCamera(List<CameraDescription> cameras) {
  for (final camera in cameras) {
    if (camera.lensDirection == CameraLensDirection.front) return camera;
  }
  return cameras.first;
}

/// True when at least one detected pose has enough confident landmarks to
/// count as a person in frame.
bool poseHasSubject(List<Pose> poses) {
  for (final pose in poses) {
    var visible = 0;
    for (final landmark in pose.landmarks.values) {
      if (landmark.likelihood >= 0.5) visible++;
    }
    if (visible >= 4) return true;
  }
  return false;
}

class PhotoMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;

  /// Called when a captured photo fails the person check (#20, #255).
  final VoidCallback? onAttemptFailed;
  
  const PhotoMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
    this.onAttemptFailed,
  }) : super(key: key);

  @override
  State<PhotoMission> createState() => _PhotoMissionState();
}

class _PhotoMissionState extends State<PhotoMission> {
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isInitialized = false;
  bool _isTakingPhoto = false;
  bool _showSuccess = false;
  int _photosTaken = 0;
  late int _photosRequired;
  String? _errorMessage;
  String? _captureError;
  bool _isCompleting = false;
  bool _completed = false;
  
  @override
  void initState() {
    super.initState();
    _photosRequired = clampMissionDifficulty(widget.difficulty); // 1-5 photos
    _initCamera();
  }
  
  Future<void> _initCamera() async {
    try {
      // Request camera permission lazily, when a photo mission actually starts,
      // rather than prompting every user at app launch (#140).
      final cameraPermission = await Permission.camera.request();
      if (!cameraPermission.isGranted) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'Camera permission is needed for this mission.';
        });
        return;
      }
      await _controller?.dispose();
      _controller = null;
      _cameras = await availableCameras();
      if (!mounted) return;
      if (_cameras == null || _cameras!.isEmpty) {
        setState(() {
          _errorMessage = 'No cameras available';
        });
        return;
      }
      
      // Use front camera if available (selfie), otherwise back camera
      final camera = selectPreferredCamera(_cameras!);
      
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      _controller = controller;
      
      await controller.initialize();
      
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _isInitialized = true;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Camera error: $e';
      });
    }
  }

  void _retryCamera() {
    setState(() {
      _errorMessage = null;
      _captureError = null;
      _isInitialized = false;
    });
    _initCamera();
  }
  
  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _completeMission() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  Future<bool> _verifyCapturedPhoto(XFile photo) async {
    if (await photo.length() <= 0) return false;
    final poseDetector = PoseDetector(
      options: PoseDetectorOptions(mode: PoseDetectionMode.single),
    );
    try {
      final poses = await poseDetector.processImage(
        InputImage.fromFilePath(photo.path),
      );
      return poseHasSubject(poses);
    } finally {
      try {
        await poseDetector.close();
      } catch (_) {
        // Ignore cleanup errors from the native detector.
      }
    }
  }
  
  Future<void> _takePhoto() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_isTakingPhoto || _isCompleting || _completed) return;
    
    setState(() {
      _isTakingPhoto = true;
      _captureError = null;
    });
    
    try {
      final photo = await _controller!.takePicture();
      final verified = await _verifyCapturedPhoto(photo);
      try {
        await File(photo.path).delete();
      } catch (_) {
        // Best-effort cleanup of the temporary capture.
      }
      if (!mounted) return;

      if (!verified) {
        setState(() {
          _isTakingPhoto = false;
          _captureError =
              'No person detected. Hold the phone so your face and shoulders are visible.';
        });
        widget.onAttemptFailed?.call();
        return;
      }

      setState(() {
        _photosTaken++;
        _isTakingPhoto = false;
      });
      
      if (_photosTaken >= _photosRequired) {
        _isCompleting = true;
        setState(() {
          _showSuccess = true;
        });
        
        await Future.delayed(const Duration(milliseconds: 600));
        _completeMission();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTakingPhoto = false;
        _captureError = 'Failed to take photo: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return _buildErrorState();
    }
    
    if (!_isInitialized) {
      return _buildLoadingState();
    }
    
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
                  const Text(
                    '📸 Take a Selfie',
                    style: TextStyle(
                      color: AppColors.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Photo $_photosTaken of $_photosRequired',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Progress bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: missionProgress(_photosTaken, _photosRequired),
                      minHeight: 8,
                      backgroundColor: AppColors.onSurfaceGhost,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color.lerp(
                          AppColors.primary,
                          AppColors.success,
                          missionProgress(_photosTaken, _photosRequired),
                        )!,
                      ),
                    ),
                  ),
                  if (_captureError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _captureError!,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 13,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
            
            // Camera preview
            Expanded(
              child: Stack(
                children: [
                  // Camera preview
                  Container(
                    margin: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: _showSuccess
                            ? AppColors.success
                            : AppColors.primary,
                        width: 3,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(21),
                      child: CameraPreview(_controller!),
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
                ],
              ),
            ),
            
            // Capture button
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: GestureDetector(
                onTap: _takePhoto,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary,
                      width: 4,
                    ),
                  ),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isTakingPhoto
                          ? AppColors.primary
                          : AppColors.primary,
                    ),
                    child: _isTakingPhoto
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                              color: AppColors.onSurface,
                              strokeWidth: 3,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt,
                            color: AppColors.background,
                            size: 36,
                          ),
                  ),
                )
                    .animate(onPlay: (c) => c.repeat())
                    .scale(
                      begin: const Offset(1.0, 1.0),
                      end: const Offset(1.05, 1.05),
                      duration: 1000.ms,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildLoadingState() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
              color: AppColors.primary,
            ),
            const SizedBox(height: 24),
            Text(
              'Initializing camera...',
              style: TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildErrorState() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                color: AppColors.error,
                size: 80,
              ),
              const SizedBox(height: 24),
              Text(
                _errorMessage!,
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 18,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Grant camera permission or fix the camera, then retry. The mission cannot be skipped.',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _retryCamera,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.background,
                ),
                child: const Text('Retry Camera'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
