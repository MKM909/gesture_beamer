import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/models/receiver_state.dart';
import '../../core/models/incoming_transfer.dart';
import '../server/file_server.dart';
import '../discovery/mdns_advertisement.dart';

final serverProvider = AsyncNotifierProvider<ServerNotifier, ReceiverState>(
  ServerNotifier.new,
);

class ServerNotifier extends AsyncNotifier<ReceiverState> {
  late final FileServer _server;
  late final MdnsAdvertisement _mdns;
  String? _currentToken;

  @override
  Future<ReceiverState> build() async {
    _server = FileServer();
    _mdns = MdnsAdvertisement();

    _server.onPrepare = _onPrepare;
    _server.onProgress = _onProgress;
    _server.onComplete = _onComplete;
    _server.onError = _onError;

    final serverFuture = _server.start(7532);
    final mdnsFuture = serverFuture.then((_) => _mdns.start(port: _server.boundPort));

    await Future.wait([serverFuture, mdnsFuture]);

    ref.onDispose(() async {
      await _server.stop();
      await _mdns.stop();
    });

    return const WaitingState();
  }

  bool _onPrepare(IncomingTransfer transfer, String token) {
    if (state.value is! WaitingState) return false;

    _currentToken = token;
    state = AsyncValue.data(IncomingAnnouncedState(
      senderName: transfer.senderName,
      fileName: transfer.fileName,
      fileSize: transfer.fileSize,
      sessionId: transfer.sessionId,
      announcedAt: transfer.announcedAt,
    ));
    return true;
  }

  void _onProgress(String sessionId, int received, int total) {
    if (state.value is ReceivingState) {
      final s = state.value as ReceivingState;
      state = AsyncValue.data(ReceivingState(
        fileName: s.fileName,
        totalBytes: total,
        receivedBytes: received,
      ));
    }
  }

  void _onComplete(String sessionId, String savedPath) async {
    final fileName = state.value is ReceivingState 
      ? (state.value as ReceivingState).fileName 
      : 'file';
    
    state = AsyncValue.data(FileReceivedState(
      fileName: fileName,
      savedPath: savedPath,
      receivedAt: DateTime.now(),
    ));

    await WakelockPlus.disable();

    Future.delayed(const Duration(seconds: 5), () {
      if (state.value is FileReceivedState) {
        state = const AsyncValue.data(WaitingState());
      }
    });
  }

  void _onError(String sessionId, String error) async {
    state = AsyncValue.data(ReceiverErrorState(message: error));
    await WakelockPlus.disable();
    Future.delayed(const Duration(seconds: 3), () {
      state = const AsyncValue.data(WaitingState());
    });
  }

  void acceptTransfer() async {
    if (state.value is IncomingAnnouncedState) {
      final s = state.value as IncomingAnnouncedState;
      await WakelockPlus.enable();
      state = AsyncValue.data(ReceivingState(
        fileName: s.fileName,
        totalBytes: s.fileSize,
        receivedBytes: 0,
      ));
    }
  }

  void rejectTransfer() {
    if (state.value is IncomingAnnouncedState) {
      state = const AsyncValue.data(WaitingState());
    }
  }
}
