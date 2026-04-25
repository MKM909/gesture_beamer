import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/models/transfer_state.dart';
import '../../core/models/peer_device.dart';
import 'transfer_service.dart';
import '../discovery/mdns_service.dart';
import '../discovery/discovery_provider.dart';
import '../gesture/gesture_provider.dart';
import '../gesture/gesture_detector_service.dart';

import 'package:flutter/services.dart';

final transferStateProvider = StateNotifierProvider<TransferStateNotifier, TransferState>(
  (ref) => TransferStateNotifier(
    transferService: TransferService(),
    mdnsService: ref.read(discoveryProvider),
    gestureService: ref.read(gestureServiceProvider),
  ),
);

class TransferStateNotifier extends StateNotifier<TransferState> {
  static const _channel = MethodChannel('com.gesturebeam/performance');
  final TransferService transferService;
  final MdnsService mdnsService;
  final GestureDetectorService gestureService;
  PeerDevice? _target;

  TransferStateNotifier({
    required this.transferService,
    required this.mdnsService,
    required this.gestureService,
  }) : super(const IdleState());

  void onPalmDetected() {
    if (state is IdleState) {
      state = const ReadyToGrabState();
    } else if (state is TargetFoundState) {
      _beginTransfer();
    }
  }

  void onFistDetected() {
    if (state is ReadyToGrabState) {
      final s = state as ReadyToGrabState;
      if (s.pendingFilePath != null) {
        _grab(s.pendingFilePath!);
      }
    }
  }

  void onFileSelected(String path, String name, int bytes) {
    state = ReadyToGrabState(pendingFilePath: path);
  }

  Future<void> _grab(String filePath) async {
    final file = File(filePath);
    state = HoldingState(
      filePath: filePath,
      fileName: filePath.split('/').last,
      fileBytes: await file.length(),
    );
    await WakelockPlus.enable(); // Prevent CPU throttling during transfer
    try { await _channel.invokeMethod('boostCpuForTransfer'); } catch (_) {}

    // Wait for the best peer from discovery
    final device = mdnsService.getBestPeer();
    if (device != null) {
      _target = device;
      state = TargetFoundState(
        filePath: filePath,
        fileName: filePath.split('/').last,
        fileBytes: await file.length(),
        desktopIp: device.ip,
        desktopPort: device.port,
      );
    } else {
      mdnsService.onDesktopFound = (foundDevice) {
        if (state is HoldingState) {
          _target = foundDevice;
          state = TargetFoundState(
            filePath: filePath,
            fileName: filePath.split('/').last,
            fileBytes: file.lengthSync(),
            desktopIp: foundDevice.ip,
            desktopPort: foundDevice.port,
          );
        }
      };
    }
  }

  Future<void> _beginTransfer() async {
    final s = state as TargetFoundState;
    state = TransferringState(fileName: s.fileName, progress: 0.0);
    gestureService.throttleForTransfer();
    try {
      await transferService.sendFile(
        filePath: s.filePath,
        target: PeerDevice(name: 'Desktop', ip: s.desktopIp, port: s.desktopPort),
        onProgress: (p) {
          state = TransferringState(fileName: s.fileName, progress: p);
        },
      );
      state = SuccessState(fileName: s.fileName);
      await WakelockPlus.disable();
      try { await _channel.invokeMethod('endBoost'); } catch (_) {}
      gestureService.restoreAfterTransfer();
      await Future.delayed(const Duration(seconds: 3));
      state = const IdleState();
    } catch (e) {
      state = ErrorState(message: e.toString());
      await WakelockPlus.disable();
      try { await _channel.invokeMethod('endBoost'); } catch (_) {}
      gestureService.restoreAfterTransfer();
      await Future.delayed(const Duration(seconds: 3));
      state = const IdleState();
    }
  }

  void reset() async {
    state = const IdleState();
    await WakelockPlus.disable();
    try { await _channel.invokeMethod('endBoost'); } catch (_) {}
  }
}
