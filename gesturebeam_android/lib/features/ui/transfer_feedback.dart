import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../core/models/transfer_state.dart';
import 'file_grab_widget.dart';

class TransferFeedback extends StatelessWidget {
  final TransferState state;
  const TransferFeedback({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (state is IdleState) {
      return const Center(
        child: Text('Show your palm to start',
          style: TextStyle(color: Colors.white54, fontSize: 24, fontWeight: FontWeight.w600),
        ),
      );
    }
    
    if (state is ReadyToGrabState) {
      final s = state as ReadyToGrabState;
      final fileMsg = s.pendingFilePath != null ? 'grab ${s.pendingFilePath!.split('/').last}' : 'select a file';
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset('assets/animations/release.json', width: 200, height: 200, animate: false),
            const SizedBox(height: 20),
            Text('Close your fist to $fileMsg',
              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (state is HoldingState) {
      final s = state as HoldingState;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset('assets/animations/grab.json', width: 200, height: 200),
            const SizedBox(height: 20),
            FileGrabWidget(fileName: s.fileName, fileBytes: s.fileBytes),
            const SizedBox(height: 20),
            const Text('Walk to desktop...',
              style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (state is TargetFoundState) {
      final s = state as TargetFoundState;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FileGrabWidget(fileName: s.fileName, fileBytes: s.fileBytes),
            const SizedBox(height: 20),
            const Text('Open palm to send!',
              style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (state is TransferringState) {
      final s = state as TransferringState;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 300,
              height: 20,
              child: SmoothProgressBar(targetProgress: s.progress),
            ),
            const SizedBox(height: 20),
            Text('Sending ${s.fileName}...',
              style: const TextStyle(color: Colors.white, fontSize: 20),
            ),
            Text('${(s.progress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ],
        ),
      );
    }

    if (state is SuccessState) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset('assets/animations/transfer_success.json', width: 250, height: 250, repeat: false),
            const SizedBox(height: 10),
            const Text('Sent successfully!',
              style: TextStyle(color: Colors.greenAccent, fontSize: 28, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (state is ErrorState) {
      final s = state as ErrorState;
      return Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          color: Colors.redAccent.withValues(alpha: 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.white),
              const SizedBox(height: 16),
              const Text('Transfer Failed',
                style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(s.message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            ],
          ),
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
          valueColor: const AlwaysStoppedAnimation(Colors.blue),
        ),
      ),
    );
  }
}
