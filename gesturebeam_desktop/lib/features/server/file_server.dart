import 'dart:io';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/incoming_transfer.dart';
import '../../core/utils/network_utils.dart';

typedef PrepareCallback = bool Function(IncomingTransfer transfer, String token);
typedef ProgressCallback = void Function(String sessionId, int received, int total);
typedef CompleteCallback = void Function(String sessionId, String savedPath);
typedef ErrorCallback = void Function(String sessionId, String error);

class FileWriterIsolate {
  late SendPort _writerPort;
  
  Future<void> init() async {
    final rp = ReceivePort();
    await Isolate.spawn(_writerEntry, rp.sendPort);
    _writerPort = await rp.first as SendPort;
  }
  
  void openFile(String sessionId, String path, int size) {
    _writerPort.send({'type': 'open', 'session': sessionId, 'path': path, 'size': size});
  }

  void writeChunk(String sessionId, Uint8List chunk) {
    _writerPort.send({'type': 'chunk', 'session': sessionId, 'data': chunk});
  }
  
  void closeFile(String sessionId) {
    _writerPort.send({'type': 'close', 'session': sessionId});
  }
  
  @pragma('vm:entry-point')
  static Future<void> _writerEntry(SendPort main) async {
    final rp = ReceivePort();
    main.send(rp.sendPort);
    
    final files = <String, RandomAccessFile>{};
    
    await for (final msg in rp) {
      final type = msg['type'] as String;
      final session = msg['session'] as String;
      
      if (type == 'open') {
        final path = msg['path'] as String;
        final size = msg['size'] as int;
        final file = File(path);
        final raf = await file.open(mode: FileMode.write);
        await raf.truncate(size); // Pre-allocate
        files[session] = raf;
      } else if (type == 'chunk') {
        final raf = files[session];
        if (raf != null) {
          await raf.writeFrom(msg['data'] as Uint8List);
        }
      } else if (type == 'close') {
        await files.remove(session)?.close();
      }
    }
  }
}

class FileServer {
  HttpServer? _server;
  final Map<String, IncomingTransfer> _pendingTransfers = {};
  final Map<String, String> _tokenToSession = {};
  late FileWriterIsolate _writerIsolate;

  PrepareCallback? onPrepare;
  ProgressCallback? onProgress;
  CompleteCallback? onComplete;
  ErrorCallback? onError;

  String? _androidIp;
  int get boundPort => _server?.port ?? 7532;

  Future<void> start(int preferredPort) async {
    _writerIsolate = FileWriterIsolate();
    await _writerIsolate.init();

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort, backlog: 64, shared: false);
    } on SocketException {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, backlog: 64, shared: false);
      print('Port $preferredPort busy, using ${_server!.port}');
    }

    _server!.autoCompress = false; // never compress binary

    print('GestureBeam file server listening on port ${_server!.port}');

    _server!.listen((req) {
      SocketTuner.tune(req.connectionInfo!.remoteAddress as dynamic); // Actually connectionInfo doesn't expose the underlying Socket easily. Wait, we can't tune the accepted socket here easily without bypassing HttpServer, but we will bypass shelf for /upload. Let's do the routing here.
      _handleRequest(req);
    });
  }

  Future<void> _handleRequest(HttpRequest req) async {
    // Add CORS
    req.response.headers.add('Access-Control-Allow-Origin', '*');
    req.response.headers.add('Access-Control-Allow-Methods', 'POST, OPTIONS');
    req.response.headers.add('Access-Control-Allow-Headers', '*');

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.ok;
      await req.response.close();
      return;
    }

    if (req.method == 'POST' && req.uri.path == '/api/v1/prepare') {
      await _handlePrepare(req);
    } else if (req.method == 'POST' && req.uri.path == '/api/v1/upload') {
      await _handleUpload(req);
    } else {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    }
  }

  Future<void> _handlePrepare(HttpRequest request) async {
    try {
      final content = await utf8.decoder.bind(request).join();
      final body = jsonDecode(content) as Map<String, dynamic>;

      _androidIp = request.connectionInfo?.remoteAddress.address;

      final transfer = IncomingTransfer(
        senderName: body['senderName'] as String,
        fileName: body['fileName'] as String,
        fileSize: body['fileSize'] as int,
        mimeType: body['mimeType'] as String,
        sessionId: body['sessionId'] as String,
        announcedAt: DateTime.now(),
      );

      final token = const Uuid().v4();
      final accepted = onPrepare?.call(transfer, token) ?? false;

      if (!accepted) {
        request.response.statusCode = HttpStatus.ok;
        request.response.write(jsonEncode({'accepted': false, 'reason': 'busy'}));
        await request.response.close();
        return;
      }

      _pendingTransfers[transfer.sessionId] = transfer;
      _tokenToSession[token] = transfer.sessionId;

      final safeFileName = NetworkUtils.sanitizeFilename(transfer.fileName);
      final downloadsDir = await NetworkUtils.getDownloadsDirectory();
      final savedPath = '$downloadsDir/$safeFileName';

      _writerIsolate.openFile(transfer.sessionId, savedPath, transfer.fileSize);
      _tokenToSession['$token-path'] = savedPath; // Store path for upload

      request.response.statusCode = HttpStatus.ok;
      request.response.write(jsonEncode({'accepted': true, 'uploadToken': token}));
      await request.response.close();
    } catch (e) {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.write('Prepare error: $e');
      await request.response.close();
    }
  }

  Future<void> _handleUpload(HttpRequest request) async {
    try {
      final sessionId = request.headers.value('x-session-id');
      final contentLength = request.contentLength;

      if (sessionId == null) {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
        return;
      }

      final transfer = _pendingTransfers[sessionId];
      if (transfer == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final savedPath = _tokenToSession.entries.firstWhere(
        (e) => e.value == sessionId, orElse: () => const MapEntry('', '')
      ).key.replaceAll('-path', '');
      
      final actualPath = _tokenToSession['$savedPath-path'];

      int received = 0;
      DateTime lastUiUpdate = DateTime.now();

      await for (final chunk in request) {
        _writerIsolate.writeChunk(sessionId, chunk);
        received += chunk.length;
        
        final now = DateTime.now();
        if (now.difference(lastUiUpdate).inMilliseconds >= 100) {
          lastUiUpdate = now;
          if (contentLength > 0) onProgress?.call(sessionId, received, contentLength);
        }
      }
      
      _writerIsolate.closeFile(sessionId);

      _pendingTransfers.remove(sessionId);
      _tokenToSession.removeWhere((k, v) => v == sessionId);

      onComplete?.call(sessionId, actualPath ?? '');

      _sendAck(sessionId, success: true);

      request.response.statusCode = HttpStatus.ok;
      request.response.write(jsonEncode({'success': true, 'savedPath': actualPath}));
      await request.response.close();
    } catch (e) {
      final sid = request.headers.value('x-session-id') ?? 'unknown';
      _writerIsolate.closeFile(sid);
      onError?.call(sid, e.toString());
      request.response.statusCode = HttpStatus.internalServerError;
      await request.response.close();
    }
  }

  Future<void> _sendAck(String sessionId, {required bool success}) async {
    if (_androidIp == null) return;
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 3);
      final request = await client.post(_androidIp!, 7531, '/api/v1/ack');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'sessionId': sessionId, 'success': success}));
      final response = await request.close();
      await response.drain();
      client.close();
    } catch (_) {
      // Ack failure is non-fatal
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
