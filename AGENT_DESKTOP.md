# AGENT_DESKTOP.md
# Build Directive: GestureBeam — Flutter Desktop App
> You are an autonomous coding agent. Read every section before writing a single line of code.
> This document is self-contained. Build the complete Flutter Desktop application from scratch using only what is described here.

---

## 0. Project Overview

You are building **GestureBeam Desktop**, the desktop half of a two-app gesture-based file transfer system. The companion app (`AGENT_ANDROID.md`) runs on Android and acts as the **sender**.

This desktop app is the **receiver**. It:
1. Advertises itself on the local WiFi via mDNS so the Android app can find it automatically
2. Detects the user's open palm via the laptop/desktop webcam using MediaPipe
3. Accepts the incoming file when an open palm is detected + a transfer is incoming
4. Runs an HTTP server that receives the file via multipart POST
5. Saves the file to the user's Downloads folder
6. Shows a stunning animated "catch" UI when the file arrives

Target platforms: **Windows**, **macOS**, **Linux** — all from one codebase.

The feature was inspired by Huawei's "AI Teleportation" on the Mate 70 series (Nov 2024), where closing your fist "grabs" a file on your phone and opening your palm on another device "drops" it there wirelessly. The Android app handles the grab; this desktop app handles the drop.

---

## 1. Tech Stack & Dependencies

### Flutter
- Min Flutter SDK: 3.19.0
- Dart SDK: >=3.3.0
- Target platforms: Windows 10+, macOS 12+, Ubuntu 20.04+

### pubspec.yaml — exact dependencies
```yaml
name: gesturebeam_desktop
description: Gesture-based file transfer — Desktop receiver

environment:
  sdk: ">=3.3.0 <4.0.0"
  flutter: ">=3.19.0"

dependencies:
  flutter:
    sdk: flutter

  # Gesture & camera
  hand_detection: ^1.0.0          # MediaPipe hands — isolate-based, non-blocking
  camera: ^0.10.5+9               # Webcam feed (Flutter desktop support)

  # Networking — receiver side
  shelf: ^1.4.1                   # Embedded HTTP server (receives uploads)
  shelf_router: ^1.1.4
  shelf_multipart: ^1.0.0         # Parse multipart file uploads in shelf
  flutter_nsd: ^0.4.0             # mDNS service advertisement

  # State management
  flutter_riverpod: ^2.5.1
  riverpod_annotation: ^2.3.4

  # UI & animation
  lottie: ^3.1.0
  flutter_animate: ^4.5.0         # Micro-animations without Lottie files
  window_manager: ^0.3.9          # Always-on-top, window sizing

  # File handling
  path_provider: ^2.1.2
  open_filex: ^4.4.1              # Open received file in system default app
  dio: ^5.4.0                     # HTTP client for the ack ping back to Android

  # Utilities
  uuid: ^4.3.3
  mime: ^1.0.5

dev_dependencies:
  flutter_test:
    sdk: flutter
  build_runner: ^2.4.8
  riverpod_generator: ^2.3.9
  flutter_lints: ^3.0.0
```

### Platform Notes
- **macOS**: Camera access requires entitlements (see Section 3)
- **Windows**: mDNS is implemented via sockets (no native OS API); `flutter_nsd` handles this internally using the `mdns` C library. Expect a Windows Firewall dialog on first launch — instruct the user to allow it.
- **Linux**: No special config needed beyond standard camera permissions

---

## 2. Project File Structure

```
gesturebeam_desktop/
├── windows/
│   └── runner/
│       └── main.cpp                      ← standard, no changes needed
├── macos/
│   ├── Runner/
│   │   ├── DebugProfile.entitlements     ← camera entitlement
│   │   └── Release.entitlements          ← camera entitlement
│   └── Podfile                           ← standard
├── linux/
│   └── (standard CMake structure)
│
├── lib/
│   ├── main.dart                         ← app entry point, window setup
│   ├── app.dart                          ← MaterialApp, routing
│   │
│   ├── core/
│   │   ├── constants.dart                ← shared port/service constants
│   │   ├── models/
│   │   │   ├── incoming_transfer.dart    ← model for a file being received
│   │   │   └── receiver_state.dart       ← sealed state machine classes
│   │   └── utils/
│   │       ├── gesture_classifier.dart   ← same debouncer as Android agent
│   │       └── network_utils.dart        ← local IP, Downloads path
│   │
│   ├── features/
│   │   ├── gesture/
│   │   │   ├── gesture_detector_service.dart   ← webcam + MediaPipe loop
│   │   │   └── gesture_provider.dart
│   │   │
│   │   ├── server/
│   │   │   ├── file_server.dart                ← shelf HTTP server
│   │   │   └── server_provider.dart
│   │   │
│   │   ├── discovery/
│   │   │   ├── mdns_advertisement.dart         ← announce self on LAN
│   │   │   └── discovery_provider.dart
│   │   │
│   │   └── ui/
│   │       ├── receiver_screen.dart            ← main window UI
│   │       ├── webcam_preview.dart             ← webcam + gesture overlay
│   │       ├── catch_animation.dart            ← file "landing" animation
│   │       ├── file_received_card.dart         ← post-receive card with open button
│   │       └── status_badge.dart              ← top corner status indicator
│   │
│   └── generated/                             ← riverpod_generator output
│
├── assets/
│   ├── animations/
│   │   ├── waiting.json                  ← Lottie: gentle pulse "ready to receive"
│   │   ├── catching.json                 ← Lottie: hands opening to catch
│   │   └── received.json                 ← Lottie: file landing / success burst
│   └── models/
│       └── gesture_recognizer.task       ← MediaPipe model (same as Android)
│
└── pubspec.yaml
```

---

## 3. Platform Configuration

### macOS — entitlements
Both `DebugProfile.entitlements` and `Release.entitlements` must include:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
    "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.device.camera</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.files.downloads.read-write</key>
    <true/>
</dict>
</plist>
```

### macOS — Info.plist
Add camera usage description:
```xml
<key>NSCameraUsageDescription</key>
<string>GestureBeam uses your camera to detect the open-palm gesture for receiving files.</string>
```

### Windows — no manifest changes needed
The Windows Firewall dialog will appear on first launch. The shelf HTTP server binds to `0.0.0.0:7532`. Users must click "Allow" for the app to receive files.

### Linux — AppArmor (Ubuntu)
On Ubuntu with Snap confinement, camera access may be blocked. Distribute as a `.deb` or AppImage to avoid Snap restrictions.

---

## 4. State Machine

The desktop receiver has its own state machine that mirrors the Android sender's states.

```dart
// lib/core/models/receiver_state.dart

sealed class ReceiverState {
  const ReceiverState();
}

/// Server running, mDNS announced, waiting for incoming transfer + palm gesture
class WaitingState extends ReceiverState {
  const WaitingState();
}

/// Android has sent /prepare handshake — transfer is imminent
/// Webcam watches for open palm to confirm acceptance
class IncomingAnnouncedState extends ReceiverState {
  final String senderName;
  final String fileName;
  final int fileSize;
  final String sessionId;
  final DateTime announcedAt;

  const IncomingAnnouncedState({
    required this.senderName,
    required this.fileName,
    required this.fileSize,
    required this.sessionId,
    required this.announcedAt,
  });
}

/// Open palm detected + incoming announced = actively receiving bytes
class ReceivingState extends ReceiverState {
  final String fileName;
  final int totalBytes;
  final int receivedBytes;
  double get progress => totalBytes > 0 ? receivedBytes / totalBytes : 0.0;

  const ReceivingState({
    required this.fileName,
    required this.totalBytes,
    required this.receivedBytes,
  });
}

/// File fully received and saved
class FileReceivedState extends ReceiverState {
  final String fileName;
  final String savedPath;
  final DateTime receivedAt;

  const FileReceivedState({
    required this.fileName,
    required this.savedPath,
    required this.receivedAt,
  });
}

/// Something went wrong
class ReceiverErrorState extends ReceiverState {
  final String message;
  const ReceiverErrorState({required this.message});
}
```

### State transition rules
```
WaitingState
  + POST /prepare received → IncomingAnnouncedState
    (auto-timeout: if no upload within 30s → back to WaitingState)

IncomingAnnouncedState
  + palmDetected (500ms) → ReceivingState (accept upload)
  + fistDetected → WaitingState (rejected by user)
  + 30s timeout → WaitingState

ReceivingState
  + upload complete → FileReceivedState
  + error → ReceiverErrorState

FileReceivedState
  + 5s auto → WaitingState
  (user can also click "Open File" button at any time)

ReceiverErrorState
  + 3s auto → WaitingState
```

---

## 5. Network Protocol (Shared with Android)

The Android agent (`AGENT_ANDROID.md`) defines the same protocol in Section 6. Reproduce it here for completeness. **Do not deviate.**

### mDNS Advertisement
The desktop registers itself as:
```
mDNS service type: _gesturebeam._tcp.local.
Service name:      GestureBeam-Desktop-{hostname}
TXT record:        role=receiver, version=1
Port:              7532
```

### HTTP Endpoints This App MUST Serve

#### POST /api/v1/prepare
Android announces an incoming file. Desktop acknowledges.

Request body:
```json
{
  "senderName": "My Phone",
  "fileName": "photo.jpg",
  "fileSize": 3145728,
  "mimeType": "image/jpeg",
  "sessionId": "uuid-v4-string"
}
```

Response (accept):
```json
{ "accepted": true, "uploadToken": "randomly-generated-token" }
```

Response (busy):
```json
{ "accepted": false, "reason": "busy" }
```

**Logic**: Accept if in `WaitingState`. Reject if in any other state. Transition to `IncomingAnnouncedState`.

#### POST /api/v1/upload
Android sends the file bytes as multipart/form-data.

Required headers:
- `X-Upload-Token`: must match token issued in /prepare
- `X-Session-Id`: must match sessionId from /prepare

Form field: `file` (binary)

On success, respond:
```json
{ "success": true, "savedPath": "/Users/user/Downloads/photo.jpg" }
```

Then immediately send ack back to Android:
```
POST http://{androidIp}:7531/api/v1/ack
{ "sessionId": "...", "success": true }
```

---

## 6. Gesture Detection on Desktop

Desktop gesture detection is architecturally identical to Android. The `hand_detection` package supports Flutter desktop. The same debounce logic applies.

### Webcam access on Flutter Desktop
The `camera` package supports macOS, Windows, and Linux for Flutter desktop. Initialize it the same way as Android:

```dart
final cameras = await availableCameras();
final webcam = cameras.first; // desktop typically has one camera
_controller = CameraController(webcam, ResolutionPreset.medium, enableAudio: false);
await _controller.initialize();
```

On desktop, `startImageStream` works the same as Android — it gives you `CameraImage` frames you pipe to `hand_detection`.

### lib/features/gesture/gesture_detector_service.dart

```dart
import 'package:camera/camera.dart';
import 'package:hand_detection/hand_detection.dart';
import '../../core/utils/gesture_classifier.dart';

typedef GestureCallback = void Function(GestureClass gesture);

class GestureDetectorService {
  CameraController? _controller;
  HandDetectorIsolate? _detector;
  final GestureDebouncer _debouncer = GestureDebouncer();
  bool _running = false;
  GestureCallback? onGesture;

  CameraController? get cameraController => _controller;

  Future<void> start() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw Exception('No camera found. Connect a webcam and restart.');
    }

    _controller = CameraController(
      cameras.first,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _controller!.initialize();

    _detector = await HandDetectorIsolate.spawn(
      enableGestures: true,
      gestureMinConfidence: 0.70,
      maxDetections: 1,
    );

    _running = true;
    _controller!.startImageStream(_processFrame);
  }

  bool _processing = false;
  Future<void> _processFrame(CameraImage image) async {
    if (!_running || _processing || _detector == null) return;
    _processing = true;
    try {
      final buffer = WriteBuffer();
      for (final plane in image.planes) {
        buffer.putUint8List(plane.bytes);
      }
      final bytes = buffer.done().buffer.asUint8List();
      final hands = await _detector!.detectHands(bytes);
      final confirmed = _debouncer.feed(hands);
      if (confirmed != null && confirmed != GestureClass.none) {
        onGesture?.call(confirmed);
      }
    } finally {
      _processing = false;
    }
  }

  Future<void> stop() async {
    _running = false;
    await _controller?.stopImageStream();
    await _controller?.dispose();
    await _detector?.dispose();
    _controller = null;
    _detector = null;
  }
}
```

### lib/core/utils/gesture_classifier.dart
*(Identical to Android — copy exactly.)*

```dart
import 'package:hand_detection/hand_detection.dart';

enum GestureClass { none, fist, palm }

class GestureDebouncer {
  static const int requiredFrames = 15;
  static const double minConfidence = 0.80;

  GestureClass _lastSeen = GestureClass.none;
  int _streak = 0;

  GestureClass? feed(List<Hand> hands) {
    if (hands.isEmpty) { _reset(); return null; }
    final hand = hands.first;
    if (!hand.hasGesture || hand.gesture!.confidence < minConfidence) {
      _reset(); return null;
    }
    final raw = _classify(hand.gesture!.type.name);
    if (raw == _lastSeen) {
      _streak++;
      if (_streak == requiredFrames) return raw;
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
```

---

## 7. HTTP File Server (shelf)

This is the core of the desktop app. The shelf server listens on port `7532` for incoming files from the Android app.

### lib/features/server/file_server.dart

```dart
import 'dart:io';
import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_multipart/shelf_multipart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:dio/dio.dart';
import '../../core/models/incoming_transfer.dart';

typedef PrepareCallback = bool Function(IncomingTransfer transfer, String token);
typedef ProgressCallback = void Function(String sessionId, int received, int total);
typedef CompleteCallback = void Function(String sessionId, String savedPath);
typedef ErrorCallback = void Function(String sessionId, String error);

class FileServer {
  static const int port = 7532;

  HttpServer? _server;
  final Map<String, IncomingTransfer> _pendingTransfers = {};
  final Map<String, String> _tokenToSession = {};

  PrepareCallback? onPrepare;
  ProgressCallback? onProgress;
  CompleteCallback? onComplete;
  ErrorCallback? onError;

  String? _androidIp; // set when /prepare arrives, used for ack

  Future<void> start() async {
    final router = Router()
      ..post('/api/v1/prepare', _handlePrepare)
      ..post('/api/v1/upload', _handleUpload);

    final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsMiddleware())
      .addHandler(router.call);

    _server = await io.serve(handler, InternetAddress.anyIPv4, port);
    print('GestureBeam file server listening on port $port');
  }

  Middleware _corsMiddleware() {
    return (Handler inner) {
      return (Request request) async {
        final response = await inner(request);
        return response.change(headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'POST, OPTIONS',
          'Access-Control-Allow-Headers': '*',
        });
      };
    };
  }

  Future<Response> _handlePrepare(Request request) async {
    try {
      final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;

      // Extract Android IP from request for ack ping later
      _androidIp = (request.headers['x-forwarded-for'] ??
                   request.context['shelf.io.connection_info'] is HttpConnectionInfo
                     ? (request.context['shelf.io.connection_info'] as HttpConnectionInfo).remoteAddress.address
                     : null);

      final transfer = IncomingTransfer(
        senderName: body['senderName'] as String,
        fileName: body['fileName'] as String,
        fileSize: body['fileSize'] as int,
        mimeType: body['mimeType'] as String,
        sessionId: body['sessionId'] as String,
        announcedAt: DateTime.now(),
      );

      final token = const Uuid().v4();

      // Ask the state machine if we should accept
      final accepted = onPrepare?.call(transfer, token) ?? false;

      if (!accepted) {
        return Response.ok(
          jsonEncode({'accepted': false, 'reason': 'busy'}),
          headers: {'Content-Type': 'application/json'},
        );
      }

      _pendingTransfers[transfer.sessionId] = transfer;
      _tokenToSession[token] = transfer.sessionId;

      return Response.ok(
        jsonEncode({'accepted': true, 'uploadToken': token}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return Response.internalServerError(body: 'Prepare error: $e');
    }
  }

  Future<Response> _handleUpload(Request request) async {
    try {
      final token = request.headers['x-upload-token'];
      final sessionId = request.headers['x-session-id'];

      if (token == null || sessionId == null) {
        return Response(400, body: 'Missing token or sessionId');
      }

      final expectedSession = _tokenToSession[token];
      if (expectedSession != sessionId) {
        return Response(403, body: 'Invalid token');
      }

      final transfer = _pendingTransfers[sessionId];
      if (transfer == null) {
        return Response(404, body: 'Session not found');
      }

      // Parse multipart form data
      if (!request.isMultipart) {
        return Response(400, body: 'Expected multipart');
      }

      final downloadsDir = await getDownloadsDirectory() ??
                           await getApplicationDocumentsDirectory();

      File? savedFile;
      int bytesReceived = 0;

      await for (final part in request.parts) {
        final disposition = part.headers['content-disposition'] ?? '';
        if (disposition.contains('name="file"')) {
          // Sanitize filename
          final safeFileName = transfer.fileName.replaceAll(RegExp(r'[^\w\s\.\-]'), '_');
          savedFile = File('${downloadsDir.path}/$safeFileName');

          final sink = savedFile.openWrite();
          await for (final chunk in part) {
            sink.add(chunk);
            bytesReceived += chunk.length;
            onProgress?.call(sessionId, bytesReceived, transfer.fileSize);
          }
          await sink.close();
        }
      }

      if (savedFile == null) {
        onError?.call(sessionId, 'No file part found in multipart body');
        return Response(400, body: 'No file part');
      }

      // Clean up
      _pendingTransfers.remove(sessionId);
      _tokenToSession.remove(token);

      // Notify state machine
      onComplete?.call(sessionId, savedFile.path);

      // Send ack back to Android
      _sendAck(sessionId, success: true);

      return Response.ok(
        jsonEncode({'success': true, 'savedPath': savedFile.path}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      onError?.call(request.headers['x-session-id'] ?? 'unknown', e.toString());
      return Response.internalServerError(body: 'Upload error: $e');
    }
  }

  Future<void> _sendAck(String sessionId, {required bool success}) async {
    if (_androidIp == null) return;
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 3)));
      await dio.post(
        'http://$_androidIp:7531/api/v1/ack',
        data: {'sessionId': sessionId, 'success': success},
      );
    } catch (_) {
      // Ack failure is non-fatal
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
```

### lib/core/models/incoming_transfer.dart

```dart
class IncomingTransfer {
  final String senderName;
  final String fileName;
  final int fileSize;
  final String mimeType;
  final String sessionId;
  final DateTime announcedAt;

  const IncomingTransfer({
    required this.senderName,
    required this.fileName,
    required this.fileSize,
    required this.mimeType,
    required this.sessionId,
    required this.announcedAt,
  });

  String get fileSizeFormatted {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
```

---

## 8. mDNS Advertisement

### lib/features/discovery/mdns_advertisement.dart

```dart
import 'dart:io';
import 'package:flutter_nsd/flutter_nsd.dart';

class MdnsAdvertisement {
  final FlutterNsd _nsd = FlutterNsd();
  bool _registered = false;

  Future<void> start() async {
    final hostname = Platform.localHostname;

    await _nsd.register(NsdServiceInfo(
      serviceName: 'GestureBeam-Desktop-$hostname',
      serviceType: '_gesturebeam._tcp.',
      port: 7532,
    ));
    _registered = true;
    print('mDNS registered: GestureBeam-Desktop-$hostname on port 7532');
  }

  Future<void> stop() async {
    if (_registered) {
      await _nsd.unregister();
      _registered = false;
    }
  }
}
```

> **Windows note**: mDNS on Windows uses raw socket multicast via the bundled C library in `flutter_nsd`. On first launch, Windows Firewall will show a dialog. The user must click "Allow" — advise them of this in your README.

> **macOS note**: mDNS works natively via Bonjour. No special setup beyond entitlements (Section 3).

---

## 9. Riverpod Providers

### lib/features/server/server_provider.dart

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

    await _server.start();
    await _mdns.start();

    ref.onDispose(() async {
      await _server.stop();
      await _mdns.stop();
    });

    return const WaitingState();
  }

  bool _onPrepare(IncomingTransfer transfer, String token) {
    // Only accept if currently waiting
    if (state.value is! WaitingState) return false;

    _currentToken = token;
    state = AsyncValue.data(IncomingAnnouncedState(
      senderName: transfer.senderName,
      fileName: transfer.fileName,
      fileSize: transfer.fileSize,
      sessionId: transfer.sessionId,
      announcedAt: transfer.announcedAt,
    ));

    // Auto-timeout: if no palm gesture + upload within 30 seconds, cancel
    Future.delayed(const Duration(seconds: 30), () {
      if (state.value is IncomingAnnouncedState) {
        state = const AsyncValue.data(WaitingState());
      }
    });

    return true;
  }

  void _onProgress(String sessionId, int received, int total) {
    final current = state.value;
    if (current is ReceivingState && current.fileName.isNotEmpty) {
      state = AsyncValue.data(ReceivingState(
        fileName: current.fileName,
        totalBytes: total,
        receivedBytes: received,
      ));
    }
  }

  void _onComplete(String sessionId, String savedPath) {
    final current = state.value;
    final fileName = current is ReceivingState ? current.fileName : 'file';

    state = AsyncValue.data(FileReceivedState(
      fileName: fileName,
      savedPath: savedPath,
      receivedAt: DateTime.now(),
    ));

    // Auto-reset after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      if (state.value is FileReceivedState) {
        state = const AsyncValue.data(WaitingState());
      }
    });
  }

  void _onError(String sessionId, String error) {
    state = AsyncValue.data(ReceiverErrorState(message: error));
    Future.delayed(const Duration(seconds: 3), () {
      state = const AsyncValue.data(WaitingState());
    });
  }

  /// Called by gesture system when palm is detected and we're in IncomingAnnouncedState
  void acceptIncoming() {
    final current = state.value;
    if (current is! IncomingAnnouncedState) return;

    state = AsyncValue.data(ReceivingState(
      fileName: current.fileName,
      totalBytes: current.fileSize,
      receivedBytes: 0,
    ));
    // The shelf server will handle the actual bytes once Android starts uploading
  }

  /// Called by gesture system when fist is detected in IncomingAnnouncedState (reject)
  void rejectIncoming() {
    state = const AsyncValue.data(WaitingState());
  }
}
```

### lib/features/gesture/gesture_provider.dart

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_detector_service.dart';
import '../../core/utils/gesture_classifier.dart';
import '../server/server_provider.dart';

final gestureServiceProvider = Provider<GestureDetectorService>((ref) {
  final service = GestureDetectorService();
  ref.onDispose(() => service.stop());
  return service;
});

final latestGestureProvider = StateProvider<GestureClass>((ref) => GestureClass.none);

/// Connects gesture output to server state transitions
final gestureListenerProvider = Provider<void>((ref) {
  final service = ref.watch(gestureServiceProvider);
  final serverNotifier = ref.watch(serverProvider.notifier);

  service.onGesture = (gesture) {
    ref.read(latestGestureProvider.notifier).state = gesture;
    final serverState = ref.read(serverProvider).value;

    if (gesture == GestureClass.palm && serverState is IncomingAnnouncedState) {
      serverNotifier.acceptIncoming();
    } else if (gesture == GestureClass.fist && serverState is IncomingAnnouncedState) {
      serverNotifier.rejectIncoming();
    }
  };
});
```

---

## 10. UI Implementation

### lib/main.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'features/ui/receiver_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();
  await windowManager.setTitle('GestureBeam — Receiver');
  await windowManager.setMinimumSize(const Size(800, 600));
  await windowManager.setSize(const Size(1000, 700));
  await windowManager.center();

  runApp(
    const ProviderScope(
      child: GestureBeamDesktopApp(),
    ),
  );
}

class GestureBeamDesktopApp extends StatelessWidget {
  const GestureBeamDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GestureBeam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFF03DAC6),
          surface: Color(0xFF1E1E2E),
        ),
        useMaterial3: true,
      ),
      home: const ReceiverScreen(),
    );
  }
}
```

### lib/features/ui/receiver_screen.dart

Main layout: split view — left half is webcam preview, right half is status panel.

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../core/models/receiver_state.dart';
import '../server/server_provider.dart';
import '../gesture/gesture_provider.dart';
import 'webcam_preview.dart';
import 'catch_animation.dart';
import 'file_received_card.dart';
import 'status_badge.dart';

class ReceiverScreen extends ConsumerStatefulWidget {
  const ReceiverScreen({super.key});

  @override
  ConsumerState<ReceiverScreen> createState() => _ReceiverScreenState();
}

class _ReceiverScreenState extends ConsumerState<ReceiverScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Start camera + gesture detection
      final service = ref.read(gestureServiceProvider);
      await service.start();
      // Connect gesture listener to server state
      ref.read(gestureListenerProvider);
      // Trigger server + mDNS startup
      ref.read(serverProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final serverState = ref.watch(serverProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      body: Row(
        children: [
          // Left: webcam
          Expanded(
            flex: 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const WebcamPreview(),
                if (serverState.value is IncomingAnnouncedState)
                  _buildPalmHint(),
              ],
            ),
          ),

          // Right: status panel
          Expanded(
            flex: 2,
            child: Container(
              color: const Color(0xFF1A1A2E),
              child: serverState.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (state) => _buildStatusPanel(state),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPanel(ReceiverState state) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // App title
          const Text('GestureBeam',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600,
                color: Color(0xFF6C63FF))),
          const Text('Gesture File Receiver',
            style: TextStyle(fontSize: 14, color: Colors.white54)),
          const SizedBox(height: 48),

          // Status badge
          StatusBadge(state: state),
          const SizedBox(height: 32),

          // State-specific content
          Expanded(child: _buildStateContent(state)),
        ],
      ),
    );
  }

  Widget _buildStateContent(ReceiverState state) {
    return switch (state) {
      WaitingState() => _WaitingContent(),
      IncomingAnnouncedState s => _IncomingContent(transfer: s),
      ReceivingState s => _ProgressContent(state: s),
      FileReceivedState s => FileReceivedCard(
          fileName: s.fileName,
          savedPath: s.savedPath,
          onOpen: () => OpenFilex.open(s.savedPath),
        ),
      ReceiverErrorState s => _ErrorContent(message: s.message),
    };
  }

  Widget _buildPalmHint() {
    return Positioned(
      bottom: 32,
      left: 0, right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF6C63FF).withOpacity(0.85),
            borderRadius: BorderRadius.circular(32),
          ),
          child: const Text(
            '✋  Open your palm to receive the file',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }
}

class _WaitingContent extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.wifi_tethering, size: 64, color: Color(0xFF03DAC6)),
        const SizedBox(height: 24),
        const Text('Ready to receive',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
        const SizedBox(height: 12),
        const Text(
          'Open GestureBeam on your Android phone,\nselect a file, and use the grab gesture.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54),
        ),
      ],
    );
  }
}

class _IncomingContent extends StatelessWidget {
  final IncomingAnnouncedState transfer;
  const _IncomingContent({required this.transfer});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CatchAnimation(),
        const SizedBox(height: 24),
        Text(transfer.fileName,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text('${transfer.fileSizeFormatted} from ${transfer.senderName}',
          style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 24),
        const Text('Open your palm in front of the camera to catch it',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF6C63FF), fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _ProgressContent extends StatelessWidget {
  final ReceivingState state;
  const _ProgressContent({required this.state});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 120, height: 120,
          child: CircularProgressIndicator(
            value: state.progress,
            strokeWidth: 8,
            backgroundColor: Colors.white12,
            color: const Color(0xFF03DAC6),
          ),
        ),
        const SizedBox(height: 24),
        Text('${(state.progress * 100).toStringAsFixed(0)}%',
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(state.fileName, style: const TextStyle(color: Colors.white54)),
      ],
    );
  }
}

class _ErrorContent extends StatelessWidget {
  final String message;
  const _ErrorContent({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
          const SizedBox(height: 16),
          Text(message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.redAccent)),
        ],
      ),
    );
  }
}
```

### lib/features/ui/webcam_preview.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_provider.dart';

class WebcamPreview extends ConsumerWidget {
  const WebcamPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(gestureServiceProvider);
    final controller = service.cameraController;
    final gesture = ref.watch(latestGestureProvider);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (controller != null && controller.value.isInitialized)
          ClipRect(
            child: OverflowBox(
              alignment: Alignment.center,
              child: CameraPreview(controller),
            ),
          )
        else
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Starting camera...', style: TextStyle(color: Colors.white54)),
              ],
            ),
          ),

        // Gesture label overlay (bottom-left)
        Positioned(
          left: 16, bottom: 16,
          child: _GestureLabel(gesture: gesture),
        ),
      ],
    );
  }
}

class _GestureLabel extends StatelessWidget {
  final GestureClass gesture;
  const _GestureLabel({required this.gesture});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (gesture) {
      GestureClass.palm => ('✋ Open palm', const Color(0xFF03DAC6)),
      GestureClass.fist => ('✊ Closed fist', const Color(0xFFFF6B6B)),
      GestureClass.none => ('· · ·', Colors.white24),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 14)),
    );
  }
}
```

### lib/features/ui/status_badge.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/models/receiver_state.dart';

class StatusBadge extends StatelessWidget {
  final ReceiverState state;
  const StatusBadge({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (state) {
      WaitingState()          => ('Waiting', const Color(0xFF03DAC6), Icons.wifi_tethering),
      IncomingAnnouncedState()=> ('Incoming!', const Color(0xFF6C63FF), Icons.download_rounded),
      ReceivingState()        => ('Receiving', Colors.orangeAccent, Icons.cloud_download),
      FileReceivedState()     => ('Received!', Colors.greenAccent, Icons.check_circle),
      ReceiverErrorState()    => ('Error', Colors.redAccent, Icons.error),
    };

    return Row(
      children: [
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ).animate(onPlay: (c) => c.repeat())
         .fadeOut(duration: 800.ms, curve: Curves.easeInOut)
         .then()
         .fadeIn(duration: 800.ms),
        const SizedBox(width: 8),
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
```

### lib/features/ui/file_received_card.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';

class FileReceivedCard extends StatelessWidget {
  final String fileName;
  final String savedPath;
  final VoidCallback onOpen;

  const FileReceivedCard({
    super.key,
    required this.fileName,
    required this.savedPath,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Lottie.asset('assets/animations/received.json',
          width: 160, height: 160, repeat: false),
        const SizedBox(height: 16),
        Text(fileName,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(savedPath,
          style: const TextStyle(color: Colors.white38, fontSize: 12),
          textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onOpen,
          icon: const Icon(Icons.open_in_new),
          label: const Text('Open File'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6C63FF)),
        ),
      ],
    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.15, end: 0);
  }
}
```

### lib/features/ui/catch_animation.dart

```dart
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter_animate/flutter_animate.dart';

class CatchAnimation extends StatelessWidget {
  const CatchAnimation({super.key});

  @override
  Widget build(BuildContext context) {
    return Lottie.asset(
      'assets/animations/catching.json',
      width: 200, height: 200,
      repeat: true,
    ).animate().scale(
      begin: const Offset(0.9, 0.9),
      end: const Offset(1.05, 1.05),
      duration: 800.ms,
      curve: Curves.easeInOut,
    ).then().scale(
      begin: const Offset(1.05, 1.05),
      end: const Offset(0.9, 0.9),
      duration: 800.ms,
    );
  }
}
```

---

## 11. Lottie Animation Assets

Download from [LottieFiles.com](https://lottiefiles.com) (free, JSON format):
- `assets/animations/waiting.json` — a gentle pulse / radar / wifi ring animation
- `assets/animations/catching.json` — hands opening, catching motion
- `assets/animations/received.json` — checkmark burst / confetti / success

Register in pubspec.yaml:
```yaml
flutter:
  assets:
    - assets/models/gesture_recognizer.task
    - assets/animations/waiting.json
    - assets/animations/catching.json
    - assets/animations/received.json
```

---

## 12. MediaPipe Model

Download:
```
https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/latest/gesture_recognizer.task
```

Place at: `assets/models/gesture_recognizer.task`

This is the same model file used by the Android app. The `hand_detection` package will find it via the asset bundle on all platforms.

---

## 13. Network Utilities

### lib/core/utils/network_utils.dart

```dart
import 'dart:io';

class NetworkUtils {
  /// Get the machine's LAN IP address (not loopback, not link-local)
  static Future<String?> getLocalIp() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback && addr.address.startsWith('192.168')) {
          return addr.address;
        }
      }
    }
    // Broader fallback
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return null;
  }

  /// Get the Downloads directory path
  static Future<String> getDownloadsPath() async {
    if (Platform.isWindows) {
      return '${Platform.environment['USERPROFILE']}\\Downloads';
    } else if (Platform.isMacOS) {
      return '${Platform.environment['HOME']}/Downloads';
    } else {
      return '${Platform.environment['HOME']}/Downloads';
    }
  }
}
```

---

## 14. Known Pitfalls & Solutions

| Problem | Solution |
|---|---|
| Camera not found on desktop | User needs a connected webcam. Show clear error message with link to camera settings. |
| mDNS not discoverable by Android | Ensure both devices are on same WiFi. Check router AP isolation is OFF. Windows Firewall must allow the app. |
| shelf_multipart not found in pub.dev | Use `shelf_multipart: ^1.0.0` — alternatively parse multipart manually using the `http_parser` package and `mime` package |
| macOS sandbox blocking network | Add `com.apple.security.network.server` and `.client` to both entitlements files |
| Port 7532 already in use | Try binding to port 0 (OS assigns), then announce the assigned port via mDNS |
| Upload arrives before gesture detected | The 30s timeout on `IncomingAnnouncedState` gives the user time to show their palm. The shelf server queues bytes normally; state machine gates them. |
| Windows CameraPreview is blank | Ensure `camera` package version supports Windows. Some versions require running the app elevated or with specific DirectShow drivers |
| File saved with wrong name | Sanitize filename: `transfer.fileName.replaceAll(RegExp(r'[^\w\s.\-]'), '_')` |
| Transfer partial / truncated | Check `sendTimeout` on Android Dio. Confirm `shelf_multipart` consumes all chunks before closing sink. |

---

## 15. Testing Checklist

Before calling this done, verify:
- [ ] App launches and window appears at correct size
- [ ] Camera preview renders (webcam feed visible)
- [ ] mDNS registers service (verify with `dns-sd -B _gesturebeam._tcp` on macOS, or `avahi-browse` on Linux)
- [ ] Android app discovers this desktop within 5 seconds on same WiFi
- [ ] `/api/v1/prepare` POST accepted when in WaitingState
- [ ] State transitions to `IncomingAnnouncedState` and UI shows "Incoming" hint
- [ ] Open palm gesture detected by webcam (watch gesture label in corner)
- [ ] State transitions to `ReceivingState` when palm detected
- [ ] `/api/v1/upload` POST accepted and progress updates in UI
- [ ] File saved to Downloads folder with correct name
- [ ] `FileReceivedState` shows with correct filename and path
- [ ] "Open File" button opens the file in the system default app
- [ ] Ack POST sent back to Android port 7531
- [ ] App returns to `WaitingState` after 5 seconds
- [ ] Closed fist in `IncomingAnnouncedState` rejects transfer (back to Waiting)
- [ ] 30-second timeout auto-cancels pending transfer

---

## 16. What NOT to Build (Scope Limits)

- No TLS/HTTPS (plain HTTP is correct for v1 LAN transfer)
- No authentication or pairing PIN (trust all devices on same LAN)
- No iOS/Android receiving — this is desktop-only
- No file browser / history of received files (just open the last one)
- No multi-file receive in a single session
- No background operation — app must be visible and in focus
- No drag-and-drop to reposition receive window

The Android sender app spec is in `AGENT_ANDROID.md`. Both apps must agree on the protocol in Section 5 — do not deviate from it. The only coupling between the two apps is the HTTP protocol and the mDNS service type string `_gesturebeam._tcp.`
