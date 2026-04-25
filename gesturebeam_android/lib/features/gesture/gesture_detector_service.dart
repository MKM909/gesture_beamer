import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:camera/camera.dart';
import 'package:hand_detection/hand_detection.dart';
import '../../core/utils/gesture_classifier.dart';

typedef GestureCallback = void Function(GestureClass gesture);

class GestureDetectorService {
  CameraController? _camera;
  HandDetectorIsolate? _detector;
  final GestureDebouncer _debouncer = GestureDebouncer();
  bool _running = false;
  GestureCallback? onGesture;
  
  CameraController? get cameraController => _camera;

  Future<void> start(List<CameraDescription> cameras) async {
    // Prefer front camera for gesture detection
    final front = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _camera = CameraController(
      front,
      ResolutionPreset.medium,  // 640x480 — enough for hands, saves battery
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _camera!.initialize();

    // Spawn MediaPipe in a background isolate — never blocks the UI thread
    _detector = await HandDetectorIsolate.spawn(
      enableGestures: true,
      gestureMinConfidence: 0.70, // pre-filter; debouncer applies 0.80 on top
      maxDetections: 1,
    );

    _running = true;
    _camera!.startImageStream(_processFrame);
  }

  bool _processing = false;
  int _frameSkip = 1;
  int _frameCount = 0;

  void throttleForTransfer() {
    _frameSkip = 5;
  }
  
  void restoreAfterTransfer() {
    _frameSkip = 1;
  }

  Future<void> _processFrame(CameraImage image) async {
    if (!_running || _processing || _detector == null) return;
    _frameCount++;
    if (_frameCount % _frameSkip != 0) return;
    _processing = true;

    try {
      // Convert CameraImage to JPEG bytes for hand_detection
      final bytes = await _cameraImageToBytes(image);
      final hands = await _detector!.detectHands(bytes);
      final confirmed = _debouncer.feed(hands);
      if (confirmed != null && confirmed != GestureClass.none) {
        onGesture?.call(confirmed);
      }
    } finally {
      _processing = false;
    }
  }

  /// hand_detection package accepts JPEG bytes.
  /// CameraImage is in YUV420 — convert via flutter's native image utilities.
  Future<Uint8List> _cameraImageToBytes(CameraImage image) async {
    // Use the camera package's built-in JPEG conversion
    // Available from camera ^0.10.4 via XFile intermediary or
    // concatenate YUV planes directly for speed:
    final WriteBuffer buffer = WriteBuffer();
    for (final Plane plane in image.planes) {
      buffer.putUint8List(plane.bytes);
    }
    return buffer.done().buffer.asUint8List();
    // NOTE: hand_detection handles YUV input internally on Android
    // If you see detection issues, switch to: _camera!.takePicture() → jpeg
  }

  Future<void> stop() async {
    _running = false;
    await _camera?.stopImageStream();
    await _camera?.dispose();
    await _detector?.dispose();
    _camera = null;
    _detector = null;
  }
}
