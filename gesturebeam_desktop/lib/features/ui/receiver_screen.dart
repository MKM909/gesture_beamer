import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_provider.dart';
import '../server/server_provider.dart';
import '../../core/models/receiver_state.dart';
import '../../core/utils/gesture_classifier.dart';
import 'status_badge.dart';
import 'catch_animation.dart';
import 'file_received_card.dart';
import 'webcam_preview.dart';

class ReceiverScreen extends ConsumerStatefulWidget {
  const ReceiverScreen({super.key});

  @override
  ConsumerState<ReceiverScreen> createState() => _ReceiverScreenState();
}

class _ReceiverScreenState extends ConsumerState<ReceiverScreen> {
  bool _cameraReady = false;
  CameraController? _cameraController;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final service = ref.read(gestureServiceProvider);
    service.onGesture = (gesture) {
      ref.read(latestGestureProvider.notifier).state = gesture;
      
      final serverState = ref.read(serverProvider).value;
      if (gesture == GestureClass.palm && serverState is IncomingAnnouncedState) {
        ref.read(serverProvider.notifier).acceptTransfer();
      }
      if (gesture == GestureClass.fist && serverState is IncomingAnnouncedState) {
        ref.read(serverProvider.notifier).rejectTransfer();
      }
    };
    try {
      await service.start();
      setState(() {
        _cameraReady = true;
        _cameraController = service.cameraController;
      });
    } catch (e) {
      // Handle camera init error
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background UI based on state
          Consumer(
            builder: (context, ref, child) {
              final state = ref.watch(serverProvider);
              final gesture = ref.watch(latestGestureProvider);
              return state.when(
                data: (data) => _buildContent(data, gesture),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              );
            },
          ),
          
          if (_cameraReady && _cameraController != null)
            Positioned(
              bottom: 20, right: 20,
              width: 240, height: 180,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: WebcamPreview(controller: _cameraController),
              ),
            ),
          
          const StatusBadge(),
        ],
      ),
    );
  }

  Widget _buildContent(ReceiverState state, GestureClass gesture) {
    if (state is WaitingState) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset('assets/animations/waiting.json', width: 300, height: 300),
            const Text('Waiting for transfer...',
              style: TextStyle(fontSize: 24, color: Colors.white54),
            ),
          ],
        ),
      );
    }

    if (state is IncomingAnnouncedState) {
      return CatchAnimation(
        senderName: state.senderName,
        fileName: state.fileName,
      );
    }

    if (state is ReceivingState) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 300, height: 20,
              child: SmoothProgressBar(targetProgress: state.progress),
            ),
            const SizedBox(height: 30),
            Text('Receiving ${state.fileName}',
              style: const TextStyle(fontSize: 24, color: Colors.white),
            ),
            Text('${(state.progress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(fontSize: 20, color: Colors.white70),
            ),
          ],
        ),
      );
    }

    if (state is FileReceivedState) {
      return FileReceivedCard(fileName: state.fileName, savedPath: state.savedPath);
    }

    if (state is ReceiverErrorState) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 80, color: Colors.redAccent),
            const SizedBox(height: 20),
            Text(state.message, style: const TextStyle(fontSize: 20, color: Colors.redAccent)),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class SmoothProgressBar extends StatefulWidget {
  final double targetProgress;
  const SmoothProgressBar({required this.targetProgress, super.key});

  @override
  State<SmoothProgressBar> createState() => _SmoothProgressBarState();
}

class _SmoothProgressBarState extends State<SmoothProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _animation = Tween<double>(begin: 0, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void didUpdateWidget(SmoothProgressBar old) {
    super.didUpdateWidget(old);
    if (widget.targetProgress != old.targetProgress) {
      _animation = Tween<double>(
        begin: _animation.value,
        end: widget.targetProgress,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (_, __) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: LinearProgressIndicator(
          value: _animation.value,
          minHeight: 20,
          backgroundColor: Colors.white24,
          valueColor: const AlwaysStoppedAnimation(Colors.blueAccent),
        ),
      ),
    );
  }
}
