import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import '../gesture/gesture_provider.dart';
import '../transfer/transfer_provider.dart';
import '../../core/utils/gesture_classifier.dart';
import '../../core/models/transfer_state.dart';
import 'camera_overlay.dart';
import 'transfer_feedback.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    final service = ref.read(gestureServiceProvider);
    service.onGesture = (gesture) {
      ref.read(latestGestureProvider.notifier).state = gesture;
      final notifier = ref.read(transferStateProvider.notifier);
      if (gesture == GestureClass.fist) notifier.onFistDetected();
      if (gesture == GestureClass.palm) notifier.onPalmDetected();
    };
    await service.start(cameras);
    setState(() {
      _cameraController = service.cameraController;
      _cameraReady = true;
    });
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles();
    if (result != null && result.files.single.path != null) {
      ref.read(transferStateProvider.notifier).onFileSelected(
        result.files.single.path!,
        result.files.single.name,
        result.files.single.size,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Layer 1: Camera preview
          if (_cameraReady && _cameraController != null)
            CameraPreview(_cameraController!),

          // Layer 2: Gesture overlay (landmark dots, gesture label)
          const CameraOverlay(),

          // Layer 3: Transfer state UI and File grab button
          Consumer(
            builder: (context, ref, child) {
              final transferState = ref.watch(transferStateProvider);
              return Stack(
                fit: StackFit.expand,
                children: [
                  TransferFeedback(state: transferState),
                  if (transferState is IdleState || transferState is ReadyToGrabState)
                    Positioned(
                      bottom: 48,
                      left: 0, right: 0,
                      child: Center(
                        child: ElevatedButton.icon(
                          onPressed: _pickFile,
                          icon: const Icon(Icons.attach_file),
                          label: const Text('Select File'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
