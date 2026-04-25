import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'gesture_detector_service.dart';
import '../../core/utils/gesture_classifier.dart';

final gestureServiceProvider = Provider<GestureDetectorService>((ref) {
  final service = GestureDetectorService();
  ref.onDispose(() => service.stop());
  return service;
});

final latestGestureProvider = StateProvider<GestureClass>((ref) => GestureClass.none);
