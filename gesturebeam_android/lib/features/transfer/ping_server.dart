import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'dart:convert';

/// Tiny HTTP server that receives the desktop's ack after file delivery
class PingServer {
  static const int port = 7531;
  HttpServer? _server;
  void Function(String sessionId, bool success)? onAck;

  Future<void> start() async {
    final router = Router()
      ..post('/api/v1/ack', (Request req) async {
        final body = jsonDecode(await req.readAsString());
        onAck?.call(body['sessionId'] as String, body['success'] as bool);
        return Response.ok('{"received":true}',
            headers: {'Content-Type': 'application/json'});
      });

    _server = await io.serve(
      Pipeline().addMiddleware(logRequests()).addHandler(router.call),
      InternetAddress.anyIPv4,
      port,
    );
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
