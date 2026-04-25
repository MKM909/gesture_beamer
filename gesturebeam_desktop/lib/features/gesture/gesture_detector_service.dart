import 'package:flutter/foundation.dart';
import 'package:camera/camera.dart';
import 'package:hand_detection/hand_detection.dart';
import '../../core/utils/gesture_classifier.dart';

typedef GestureCallback = void Function(GestureClass gesture);

class GestureDetectorService {
  CameraController? _controller;
  HandDetectorIsolate? _detector;
  final GestureDebouncer _debouncer = GestureDebouncer();
  bool _running = false;
  GestureCallback? onGesture;

  CameraController? get cameraController => _controller;

  Future<void> start() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw Exception('No camera found. Connect a webcam and restart.');
    }

    _controller = CameraController(
      cameras.first,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _controller!.initialize();

    _detector = await HandDetectorIsolate.spawn(
      enableGestures: true,
      gestureMinConfidence: 0.70,
      maxDetections: 1,
    );

    _running = true;
    _controller!.startImageStream(_processFrame);
  }

  bool _processing = false;
  Future<void> _processFrame(CameraImage image) async {
    if (!_running || _processing || _detector == null) return;
    _processing = true;
    try {
      final buffer = WriteBuffer();
      for (final plane in image.planes) {
        buffer.putUint8List(plane.bytes);
      }
      final bytes = buffer.done().buffer.asUint8List();
      final hands = await _detector!.detectHands(bytes);
      final confirmed = _debouncer.feed(hands);
      if (confirmed != null && confirmed != GestureClass.none) {
        onGesture?.call(confirmed);
      }
    } finally {
      _processing = false;
    }
  }

  Future<void> stop() async {
    _running = false;
    await _controller?.stopImageStream();
    await _controller?.dispose();
    await _detector?.dispose();
    _controller = null;
    _detector = null;
  }
}
