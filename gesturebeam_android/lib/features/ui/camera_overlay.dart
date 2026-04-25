import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../gesture/gesture_provider.dart';
import '../../core/utils/gesture_classifier.dart';

class CameraOverlay extends ConsumerWidget {
  const CameraOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latestGesture = ref.watch(latestGestureProvider);

    if (latestGesture == GestureClass.none) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 60,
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
            latestGesture.name.toUpperCase(),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2),
          ),
        ),
      ),
    );
  }
}
