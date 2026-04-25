import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_provider.dart';
import '../../core/utils/gesture_classifier.dart';

class WebcamPreview extends ConsumerWidget {
  final CameraController? controller;
  
  const WebcamPreview({super.key, this.controller});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (controller == null || !controller!.value.isInitialized) {
      return const SizedBox.shrink();
    }

    final gesture = ref.watch(latestGestureProvider);

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controller!),
        if (gesture != GestureClass.none)
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  gesture.name.toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
