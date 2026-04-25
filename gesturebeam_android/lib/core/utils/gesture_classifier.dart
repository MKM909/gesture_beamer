import 'package:hand_detection/hand_detection.dart';

enum GestureClass { none, fist, palm }

class GestureDebouncer {
  static const int requiredFrames = 15;
  static const double minConfidence = 0.80;

  GestureClass _lastSeen = GestureClass.none;
  int _streak = 0;

  /// Feed each frame result. Returns a confirmed gesture only when
  /// the same gesture has been held for [requiredFrames] frames.
  GestureClass? feed(List<Hand> hands) {
    if (hands.isEmpty) {
      _reset();
      return null;
    }

    final hand = hands.first;
    if (!hand.hasGesture || hand.gesture!.confidence < minConfidence) {
      _reset();
      return null;
    }

    final raw = _classify(hand.gesture!.type.name);
    if (raw == _lastSeen) {
      _streak++;
      if (_streak == requiredFrames) {
        return raw; // confirmed!
      }
    } else {
      _lastSeen = raw;
      _streak = 1;
    }
    return null;
  }

  GestureClass _classify(String label) {
    switch (label) {
      case 'Closed_Fist': return GestureClass.fist;
      case 'Open_Palm':   return GestureClass.palm;
      default:            return GestureClass.none;
    }
  }

  void _reset() {
    _lastSeen = GestureClass.none;
    _streak = 0;
  }
}
