import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:rhttp/rhttp.dart';
import '../../core/models/peer_device.dart';

sealed class TransferCommand {}

class StartTransfer extends TransferCommand {
  final String filePath;
  final String desktopIp;
  final int desktopPort;
  final String sessionId;
  
  StartTransfer({
    required this.filePath,
    required this.desktopIp,
    required this.desktopPort,
    required this.sessionId,
  });
}

class CancelTransfer extends TransferCommand {}

sealed class TransferEvent {}

class TransferProgress extends TransferEvent {
  final int sent;
  final int total;
  TransferProgress({required this.sent, required this.total});
}

class TransferComplete extends TransferEvent {}

class TransferFailed extends TransferEvent {
  final String error;
  TransferFailed({required this.error});
}

class TransferService {
  Isolate? _isolate;
  SendPort? _sendPort;
  final _events = StreamController<TransferEvent>.broadcast();

  Stream<TransferEvent> get events => _events.stream;

  Future<bool> sendFile({
    required String filePath,
    required PeerDevice target,
    required void Function(double progress) onProgress,
  }) async {
    final completer = Completer<bool>();
    
    final sessionId = DateTime.now().millisecondsSinceEpoch.toString();

    // Start isolate if not started
    if (_isolate == null) {
      final receivePort = ReceivePort();
      _isolate = await Isolate.spawn(
        _transferIsolateEntry,
        receivePort.sendPort,
      );
      
      _sendPort = await receivePort.first as SendPort;
      
      receivePort.skip(1).listen((msg) {
        if (msg is TransferProgress) {
          if (msg.total > 0) onProgress(msg.sent / msg.total);
        } else if (msg is TransferComplete) {
          if (!completer.isCompleted) completer.complete(true);
        } else if (msg is TransferFailed) {
          if (!completer.isCompleted) completer.completeError(Exception(msg.error));
        }
      });
    }

    _sendPort!.send(StartTransfer(
      filePath: filePath,
      desktopIp: target.ip,
      desktopPort: target.port,
      sessionId: sessionId,
    ));

    return completer.future;
  }

  @pragma('vm:entry-point')
  static Future<void> _transferIsolateEntry(SendPort mainSendPort) async {
    await Rhttp.init();
    
    final receivePort = ReceivePort();
    mainSendPort.send(receivePort.sendPort);
    
    final client = await RhttpClient.create();

    await for (final msg in receivePort) {
      if (msg is StartTransfer) {
        await _doTransfer(msg, mainSendPort, client);
      } else if (msg is CancelTransfer) {
        break;
      }
    }
  }

  static Future<void> _doTransfer(
    StartTransfer cmd, SendPort mainSendPort, RhttpClient client
  ) async {
    final file = File(cmd.filePath);
    if (!await file.exists()) {
      mainSendPort.send(TransferFailed(error: 'File not found'));
      return;
    }
    
    final fileSize = await file.length();
    final fileName = cmd.filePath.split('/').last;

    try {
      // Step 1: Handshake
      final handshakeResp = await client.post(
        'http://${cmd.desktopIp}:${cmd.desktopPort}/api/v1/prepare',
        headers: HttpHeaders.rawMap({
          'Content-Type': 'application/json',
        }),
        body: HttpBody.json({
          'senderName': 'GestureBeam Android',
          'fileName': fileName,
          'fileSize': fileSize,
          'mimeType': 'application/octet-stream',
          'sessionId': cmd.sessionId,
        }),
      );

      // We don't parse the response here if it's 200 we assume ok, 
      // but if the server sends JSON we could parse it. Let's just check status code.
      if (handshakeResp.statusCode != 200) {
        mainSendPort.send(TransferFailed(error: 'Desktop rejected transfer: ${handshakeResp.statusCode}'));
        return;
      }

      int sent = 0;
      DateTime lastUiUpdate = DateTime.now();
      const uiUpdateInterval = Duration(milliseconds: 100);

      Stream<List<int>> _bufferedFileStream(String path, {int chunkSize = 512 * 1024}) async* {
        final file = File(path);
        final raf = await file.open(mode: FileMode.read);
        try {
          while (true) {
            final chunk = await raf.read(chunkSize);
            if (chunk.isEmpty) break;
            yield chunk;
          }
        } finally {
          await raf.close();
        }
      }

      final stream = _bufferedFileStream(cmd.filePath).map((chunk) {
        sent += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastUiUpdate) >= uiUpdateInterval) {
          lastUiUpdate = now;
          mainSendPort.send(TransferProgress(sent: sent, total: fileSize));
        }
        return chunk;
      });

      // Step 2: Upload raw binary
      await client.post(
        'http://${cmd.desktopIp}:${cmd.desktopPort}/api/v1/upload',
        headers: HttpHeaders.rawMap({
          'Content-Type': 'application/octet-stream',
          'Content-Length': fileSize.toString(),
          'X-Session-Id': cmd.sessionId,
          'X-File-Name': Uri.encodeComponent(fileName),
        }),
        body: HttpBody.stream(stream, length: fileSize),
      );

      mainSendPort.send(TransferComplete());
    } catch (e) {
      mainSendPort.send(TransferFailed(error: e.toString()));
    }
  }

  void dispose() {
    _sendPort?.send(CancelTransfer());
    _isolate?.kill();
    _events.close();
  }
}
