# AGENT_ANDROID.md
# Build Directive: GestureBeam — Android Flutter App
> You are an autonomous coding agent. Read every section before writing a single line of code.
> This document is self-contained. Build the complete Android Flutter application from scratch using only what is described here.

---

## 0. Project Overview

You are building **GestureBeam**, the Android half of a two-app gesture-based file transfer system inspired by Huawei's "AI Teleportation" feature (Mate 70 / HarmonyOS Next, Nov 2024).

The user opens their **palm** over a file on their phone screen → closes their **fist** to "grab" it → walks to a nearby desktop running `GestureBeam Desktop` → opens their **palm** in front of the desktop webcam → the file teleports there wirelessly.

This app is the **sender**. It:
1. Detects hand gestures in real time via the front camera
2. Lets the user "grab" a file with a fist gesture
3. Discovers the nearby desktop via mDNS on the same WiFi
4. Transfers the grabbed file to the desktop via HTTP multipart POST
5. Shows animated transfer feedback in the UI

The companion app spec is in `AGENT_DESKTOP.md`. Both apps must speak the same network protocol (defined in Section 6).

---

## 1. Tech Stack & Dependencies

### Flutter
- Min Flutter SDK: 3.19.0
- Dart SDK: >=3.3.0
- Target Android API: 26+ (minSdk 26, targetSdk 34)

### pubspec.yaml — exact dependencies
```yaml
name: gesturebeam_android
description: Gesture-based file transfer — Android sender

environment:
  sdk: ">=3.3.0 <4.0.0"
  flutter: ">=3.19.0"

dependencies:
  flutter:
    sdk: flutter

  # Gesture & camera
  hand_detection: ^1.0.0          # MediaPipe hands — isolate-based, non-blocking
  camera: ^0.10.5+9               # Live camera feed

  # Networking
  flutter_nsd: ^0.4.0             # mDNS service discovery + registration
  dio: ^5.4.0                     # HTTP client with multipart upload + progress
  web_socket_channel: ^2.4.0      # State sync WebSocket to desktop
  shelf: ^1.4.1                   # Embedded HTTP server (for ping/ack endpoint)
  shelf_router: ^1.1.4

  # File handling
  file_picker: ^8.0.0             # File selection dialog
  path_provider: ^2.1.2
  mime: ^1.0.5                    # MIME type detection

  # State management
  flutter_riverpod: ^2.5.1
  riverpod_annotation: ^2.3.4

  # UI
  lottie: ^3.1.0                  # Grab/release animations
  permission_handler: ^11.3.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  build_runner: ^2.4.8
  riverpod_generator: ^2.3.9
  flutter_lints: ^3.0.0
```

### Android Native (Kotlin)
The `hand_detection` Flutter package wraps MediaPipe internally — **no manual Kotlin native module is required** for gesture detection. However you MUST configure the Android project correctly (see Section 3).

---

## 2. Project File Structure

```
gesturebeam_android/
├── android/
│   ├── app/
│   │   ├── src/main/
│   │   │   ├── AndroidManifest.xml       ← permissions + service declarations
│   │   │   └── kotlin/com/gesturebeam/
│   │   │       └── MainActivity.kt       ← standard FlutterActivity, no extras needed
│   │   └── build.gradle                  ← minSdk 26, GPU delegate config
│   └── build.gradle
├── lib/
│   ├── main.dart                         ← app entry point, ProviderScope
│   ├── app.dart                          ← MaterialApp, routing
│   │
│   ├── core/
│   │   ├── constants.dart                ← port numbers, service names, timeouts
│   │   ├── models/
│   │   │   ├── peer_device.dart          ← discovered desktop model
│   │   │   ├── transfer_state.dart       ← enum + sealed class for state machine
│   │   │   └── grabbed_file.dart         ← the file being held
│   │   └── utils/
│   │       ├── gesture_classifier.dart   ← fist/palm logic on top of hand_detection
│   │       └── network_utils.dart        ← get local IP address
│   │
│   ├── features/
│   │   ├── gesture/
│   │   │   ├── gesture_detector_service.dart   ← camera + hand_detection loop
│   │   │   └── gesture_provider.dart           ← Riverpod provider
│   │   │
│   │   ├── discovery/
│   │   │   ├── mdns_service.dart               ← register self + discover desktop
│   │   │   └── discovery_provider.dart
│   │   │
│   │   ├── transfer/
│   │   │   ├── transfer_service.dart           ← HTTP multipart upload via Dio
│   │   │   ├── transfer_provider.dart
│   │   │   └── ping_server.dart                ← tiny shelf server for desktop ping
│   │   │
│   │   └── ui/
│   │       ├── home_screen.dart                ← main screen
│   │       ├── camera_overlay.dart             ← camera preview + gesture overlay
│   │       ├── file_grab_widget.dart           ← the file "orb" that follows the fist
│   │       └── transfer_feedback.dart          ← progress + success animation
│   │
│   └── generated/                              ← riverpod_generator output
│
├── assets/
│   ├── animations/
│   │   ├── grab.json                     ← Lottie: hand closing around file
│   │   ├── release.json                  ← Lottie: hand opening, file flying away
│   │   └── transfer_success.json         ← Lottie: check mark burst
│   └── models/
│       └── gesture_recognizer.task       ← MediaPipe gesture model bundle (downloaded)
│
└── pubspec.yaml
```

---

## 3. Android Configuration

### android/app/build.gradle
```groovy
android {
    compileSdkVersion 34
    defaultConfig {
        applicationId "com.gesturebeam.android"
        minSdkVersion 26
        targetSdkVersion 34
        versionCode 1
        versionName "1.0.0"
    }
    buildTypes {
        release {
            minifyEnabled false
        }
    }
    // Required for MediaPipe GPU delegate
    aaptOptions {
        noCompress "tflite", "task"
    }
}
```

### android/app/src/main/AndroidManifest.xml — required permissions
```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- Camera for gesture detection -->
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-feature android:name="android.hardware.camera" android:required="true" />

    <!-- Networking -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />

    <!-- File access -->
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />
    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />

    <application
        android:label="GestureBeam"
        android:usesCleartextTraffic="true">  <!-- allow HTTP to desktop on LAN -->
        
        <activity android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
```

> **CRITICAL**: `android:usesCleartextTraffic="true"` is required because the LAN HTTP transfer to the desktop uses plain HTTP (no TLS). For a production build you would generate a self-signed cert per device (as LocalSend does), but for v1 plain HTTP is correct.

> **CRITICAL**: `CHANGE_WIFI_MULTICAST_STATE` is required for mDNS multicast packets to reach the WiFi chip. Without it, `flutter_nsd` discovery silently fails on Android.

---

## 4. State Machine — The Heart of the App

This is the most important design decision. The entire app flows through these states.

```dart
// lib/core/models/transfer_state.dart

enum GestureEvent {
  palmDetected,      // open hand seen for 500ms
  fistDetected,      // closed fist seen for 500ms (grab)
  palmReleasedOverTarget, // open hand seen + desktop is nearby
  transferComplete,
  transferFailed,
  reset,
}

sealed class TransferState {
  const TransferState();
}

/// Waiting for user to show palm + select file
class IdleState extends TransferState {
  const IdleState();
}

/// Palm detected → file picker shown / file selected
class ReadyToGrabState extends TransferState {
  final String? pendingFilePath;
  const ReadyToGrabState({this.pendingFilePath});
}

/// Fist closed — file is "in hand". mDNS discovery running.
class HoldingState extends TransferState {
  final String filePath;
  final String fileName;
  final int fileBytes;
  const HoldingState({
    required this.filePath,
    required this.fileName,
    required this.fileBytes,
  });
}

/// Desktop found via mDNS while in HoldingState
class TargetFoundState extends TransferState {
  final String filePath;
  final String fileName;
  final int fileBytes;
  final String desktopIp;
  final int desktopPort;
  const TargetFoundState({
    required this.filePath,
    required this.fileName,
    required this.fileBytes,
    required this.desktopIp,
    required this.desktopPort,
  });
}

/// Palm opened over desktop — HTTP upload in progress
class TransferringState extends TransferState {
  final String fileName;
  final double progress; // 0.0 → 1.0
  const TransferringState({required this.fileName, required this.progress});
}

/// Upload complete
class SuccessState extends TransferState {
  final String fileName;
  const SuccessState({required this.fileName});
}

/// Something went wrong
class ErrorState extends TransferState {
  final String message;
  const ErrorState({required this.message});
}
```

### State transition rules
```
IdleState
  + palmDetected (500ms) → ReadyToGrabState (show file picker)
  + file selected → ReadyToGrabState(filePath)

ReadyToGrabState
  + fistDetected (500ms) → HoldingState
    → simultaneously start mDNS discovery

HoldingState
  + desktop found via mDNS → TargetFoundState
  + palm detected + desktop found → TransferringState (start upload)
  + fist released (no target) → ReadyToGrabState

TargetFoundState
  + palmDetected (500ms) → TransferringState (start upload)
  + fist opened (no target) → HoldingState (lost target)

TransferringState
  + upload complete → SuccessState
  + upload error → ErrorState

SuccessState/ErrorState
  + 3 seconds auto → IdleState
```

---

## 5. Gesture Detection Implementation

### How MediaPipe gesture recognition works
The `hand_detection` package wraps MediaPipe's two-stage pipeline:
1. **Palm detector** — locates hand bounding boxes in the full frame
2. **Hand landmark model** — finds 21 3D keypoints within each bounding box
3. **Gesture classifier** — classifies the keypoint configuration into one of 7 built-in gestures

The 7 built-in gesture labels you care about:
- `Closed_Fist` → **grab** trigger
- `Open_Palm` → **release** trigger
- `Unknown` → ignore

### Gesture debounce — critical for UX
Raw per-frame gesture output is noisy. You MUST debounce:
- Require the same gesture class for **15 consecutive frames** (≈ 500ms at 30fps)
- Confidence threshold: **0.80** minimum
- Reset counter if gesture changes between frames

### lib/core/utils/gesture_classifier.dart
```dart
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
```

### lib/features/gesture/gesture_detector_service.dart
```dart
import 'package:camera/camera.dart';
import 'package:hand_detection/hand_detection.dart';
import '../../core/utils/gesture_classifier.dart';

typedef GestureCallback = void Function(GestureClass gesture);

class GestureDetectorService {
  CameraController? _camera;
  HandDetectorIsolate? _detector;
  final GestureDebouncer _debouncer = GestureDebouncer();
  bool _running = false;
  GestureCallback? onGesture;

  Future<void> start(List<CameraDescription> cameras) async {
    // Prefer front camera for gesture detection
    final front = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _camera = CameraController(
      front,
      ResolutionPreset.medium,  // 640x480 — enough for hands, saves battery
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _camera!.initialize();

    // Spawn MediaPipe in a background isolate — never blocks the UI thread
    _detector = await HandDetectorIsolate.spawn(
      enableGestures: true,
      gestureMinConfidence: 0.70, // pre-filter; debouncer applies 0.80 on top
      maxDetections: 1,
    );

    _running = true;
    _camera!.startImageStream(_processFrame);
  }

  bool _processing = false;
  Future<void> _processFrame(CameraImage image) async {
    if (!_running || _processing || _detector == null) return;
    _processing = true;

    try {
      // Convert CameraImage to JPEG bytes for hand_detection
      final bytes = await _cameraImageToBytes(image);
      final hands = await _detector!.detectHands(bytes);
      final confirmed = _debouncer.feed(hands);
      if (confirmed != null && confirmed != GestureClass.none) {
        onGesture?.call(confirmed);
      }
    } finally {
      _processing = false;
    }
  }

  /// hand_detection package accepts JPEG bytes.
  /// CameraImage is in YUV420 — convert via flutter's native image utilities.
  Future<Uint8List> _cameraImageToBytes(CameraImage image) async {
    // Use the camera package's built-in JPEG conversion
    // Available from camera ^0.10.4 via XFile intermediary or
    // concatenate YUV planes directly for speed:
    final WriteBuffer buffer = WriteBuffer();
    for (final Plane plane in image.planes) {
      buffer.putUint8List(plane.bytes);
    }
    return buffer.done().buffer.asUint8List();
    // NOTE: hand_detection handles YUV input internally on Android
    // If you see detection issues, switch to: _camera!.takePicture() → jpeg
  }

  Future<void> stop() async {
    _running = false;
    await _camera?.stopImageStream();
    await _camera?.dispose();
    await _detector?.dispose();
    _camera = null;
    _detector = null;
  }
}
```

---

## 6. Network Protocol (Shared with Desktop)

Both apps MUST implement this exact protocol. The desktop agent has the same spec.

### Service advertisement
| Field | Value |
|---|---|
| mDNS service type | `_gesturebeam._tcp.local.` |
| Service name | `GestureBeam-Desktop-{hostname}` |
| TXT record `version` | `1` |
| TXT record `role` | `receiver` (desktop) or `sender` (android) |
| Port | `7532` (HTTP file receiver on desktop) |

### Android registers itself as:
```
service name: GestureBeam-Android-{deviceName}
role: sender
port: 7531   (Android's ping/ack server)
```

### HTTP Transfer Protocol (Android → Desktop)

**Step 1: Handshake** — Android announces incoming file
```
POST http://{desktopIp}:7532/api/v1/prepare
Content-Type: application/json

{
  "senderName": "My Phone",
  "fileName": "photo.jpg",
  "fileSize": 3145728,
  "mimeType": "image/jpeg",
  "sessionId": "uuid-v4"
}
```

Desktop responds:
```json
{ "accepted": true, "uploadToken": "abc123" }
```
or
```json
{ "accepted": false, "reason": "busy" }
```

**Step 2: Upload** — chunked multipart POST
```
POST http://{desktopIp}:7532/api/v1/upload
Content-Type: multipart/form-data; boundary=---GesturBeam

Headers:
  X-Upload-Token: abc123
  X-Session-Id: uuid-v4

Body: multipart with field name "file"
```

Desktop responds:
```json
{ "success": true, "savedPath": "/Users/user/Downloads/photo.jpg" }
```

**Step 3: Ack ping** — desktop pings Android to close the loop
```
POST http://{androidIp}:7531/api/v1/ack
{ "sessionId": "uuid-v4", "success": true }
```

---

## 7. mDNS Discovery Implementation

### lib/features/discovery/mdns_service.dart
```dart
import 'package:flutter_nsd/flutter_nsd.dart';
import '../core/models/peer_device.dart';

class MdnsService {
  final FlutterNsd _nsd = FlutterNsd();
  PeerDevice? discoveredDesktop;
  void Function(PeerDevice)? onDesktopFound;
  void Function()? onDesktopLost;

  /// Register Android as a sender on the network
  Future<void> registerSelf({required String deviceName, required int port}) async {
    await _nsd.register(NsdServiceInfo(
      serviceName: 'GestureBeam-Android-$deviceName',
      serviceType: '_gesturebeam._tcp.',
      port: port,
    ));
  }

  /// Scan for the desktop receiver
  Future<void> startDiscovery() async {
    _nsd.stream.listen((NsdServiceInfo info) {
      if (info.serviceType == '_gesturebeam._tcp.') {
        // Filter for receiver role in service name
        if (info.serviceName?.contains('Desktop') ?? false) {
          final device = PeerDevice(
            name: info.serviceName ?? 'Desktop',
            ip: info.hostAddresses?.first.address ?? '',
            port: info.port ?? 7532,
          );
          discoveredDesktop = device;
          onDesktopFound?.call(device);
        }
      }
    }, onError: (e) {
      // Discovery errors are non-fatal — retry
    });

    // NOTE: service name must end with a dot on Android
    await _nsd.discoverServices('_gesturebeam._tcp.');
  }

  Future<void> stopDiscovery() async {
    await _nsd.stopDiscovery();
  }

  Future<void> dispose() async {
    await stopDiscovery();
    await _nsd.unregister();
  }
}
```

### lib/core/models/peer_device.dart
```dart
class PeerDevice {
  final String name;
  final String ip;
  final int port;

  const PeerDevice({required this.name, required this.ip, required this.port});

  bool get isValid => ip.isNotEmpty && port > 0;

  String get baseUrl => 'http://$ip:$port';
}
```

---

## 8. Transfer Service Implementation

### lib/features/transfer/transfer_service.dart
```dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:mime/mime.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/peer_device.dart';

typedef ProgressCallback = void Function(double progress);

class TransferService {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 120),
  ));

  /// Full two-step transfer: handshake then upload
  Future<bool> sendFile({
    required String filePath,
    required PeerDevice target,
    required ProgressCallback onProgress,
  }) async {
    final file = File(filePath);
    final fileName = file.path.split('/').last;
    final fileSize = await file.length();
    final mimeType = lookupMimeType(filePath) ?? 'application/octet-stream';
    final sessionId = const Uuid().v4();

    // Step 1: Handshake
    final handshakeResp = await _dio.post(
      '${target.baseUrl}/api/v1/prepare',
      data: {
        'senderName': 'GestureBeam Android',
        'fileName': fileName,
        'fileSize': fileSize,
        'mimeType': mimeType,
        'sessionId': sessionId,
      },
    );

    if (handshakeResp.data['accepted'] != true) {
      throw Exception('Desktop rejected transfer: ${handshakeResp.data['reason']}');
    }
    final uploadToken = handshakeResp.data['uploadToken'] as String;

    // Step 2: Upload
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
        contentType: DioMediaType.parse(mimeType),
      ),
    });

    await _dio.post(
      '${target.baseUrl}/api/v1/upload',
      data: formData,
      options: Options(headers: {
        'X-Upload-Token': uploadToken,
        'X-Session-Id': sessionId,
      }),
      onSendProgress: (sent, total) {
        if (total > 0) onProgress(sent / total);
      },
    );

    return true;
  }
}
```

### lib/features/transfer/ping_server.dart
```dart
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
```

---

## 9. Riverpod State Providers

### lib/features/gesture/gesture_provider.dart
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_detector_service.dart';
import '../../core/utils/gesture_classifier.dart';

final gestureServiceProvider = Provider<GestureDetectorService>((ref) {
  final service = GestureDetectorService();
  ref.onDispose(() => service.stop());
  return service;
});

final latestGestureProvider = StateProvider<GestureClass>((ref) => GestureClass.none);
```

### lib/features/transfer/transfer_provider.dart
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/transfer_state.dart';
import '../../core/models/peer_device.dart';
import '../transfer/transfer_service.dart';
import '../discovery/mdns_service.dart';

final transferStateProvider = StateNotifierProvider<TransferStateNotifier, TransferState>(
  (ref) => TransferStateNotifier(
    transferService: TransferService(),
    mdnsService: MdnsService(),
  ),
);

class TransferStateNotifier extends StateNotifier<TransferState> {
  final TransferService transferService;
  final MdnsService mdnsService;
  PeerDevice? _target;

  TransferStateNotifier({
    required this.transferService,
    required this.mdnsService,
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
    // Start mDNS discovery while user walks to desktop
    mdnsService.onDesktopFound = (device) {
      _target = device;
      if (state is HoldingState) {
        final s = state as HoldingState;
        state = TargetFoundState(
          filePath: s.filePath,
          fileName: s.fileName,
          fileBytes: s.fileBytes,
          desktopIp: device.ip,
          desktopPort: device.port,
        );
      }
    };
    await mdnsService.startDiscovery();
  }

  Future<void> _beginTransfer() async {
    final s = state as TargetFoundState;
    state = TransferringState(fileName: s.fileName, progress: 0.0);
    try {
      await transferService.sendFile(
        filePath: s.filePath,
        target: PeerDevice(name: 'Desktop', ip: s.desktopIp, port: s.desktopPort),
        onProgress: (p) {
          state = TransferringState(fileName: s.fileName, progress: p);
        },
      );
      state = SuccessState(fileName: s.fileName);
      await Future.delayed(const Duration(seconds: 3));
      state = const IdleState();
    } catch (e) {
      state = ErrorState(message: e.toString());
      await Future.delayed(const Duration(seconds: 3));
      state = const IdleState();
    }
  }

  void reset() => state = const IdleState();
}
```

---

## 10. UI Implementation

### lib/features/ui/home_screen.dart

The main screen has three layers stacked:
1. **Camera preview** (full screen, front camera) — `CameraPreview` widget
2. **Gesture overlay** — shows hand landmark dots + current gesture label
3. **State overlay** — shows the current transfer state (file orb, progress bar, etc.)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../gesture/gesture_provider.dart';
import '../transfer/transfer_provider.dart';
import 'camera_overlay.dart';
import 'transfer_feedback.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    final service = ref.read(gestureServiceProvider);
    service.onGesture = (gesture) {
      ref.read(latestGestureProvider.notifier).state = gesture;
      final notifier = ref.read(transferStateProvider.notifier);
      if (gesture == GestureClass.fist) notifier.onFistDetected();
      if (gesture == GestureClass.palm) notifier.onPalmDetected();
    };
    await service.start(cameras);
    setState(() {
      _cameraController = service.cameraController;
      _cameraReady = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final transferState = ref.watch(transferStateProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Layer 1: Camera preview
          if (_cameraReady && _cameraController != null)
            CameraPreview(_cameraController!),

          // Layer 2: Gesture overlay (landmark dots, gesture label)
          const CameraOverlay(),

          // Layer 3: Transfer state UI
          TransferFeedback(state: transferState),

          // File grab button (bottom center) — tap to open file picker
          if (transferState is IdleState || transferState is ReadyToGrabState)
            Positioned(
              bottom: 48,
              left: 0, right: 0,
              child: Center(child: _FilePickerButton()),
            ),
        ],
      ),
    );
  }
}
```

### lib/features/ui/transfer_feedback.dart

Shows contextual UI for each state:
- `IdleState` → faint "Show your palm to start" hint
- `ReadyToGrabState` → "Close your fist to grab [filename]"
- `HoldingState` → animated file orb + "Walk to desktop…"
- `TargetFoundState` → orb pulses green + "Open palm to send!"
- `TransferringState` → circular progress indicator + bytes sent
- `SuccessState` → Lottie success animation
- `ErrorState` → error message in red

The file orb in `HoldingState` is a `Container` with a `BoxDecoration` (circular, blurred border), containing a file-type icon, animated with a gentle float via `AnimationController` + `TweenSequence`.

### Lottie animations
You need 3 Lottie JSON files in `assets/animations/`. Get them from [LottieFiles.com](https://lottiefiles.com) (free):
- `grab.json` — any "hand close / grab" animation
- `release.json` — any "hand open / release" animation  
- `transfer_success.json` — any "checkmark / success" animation

---

## 11. Permissions Request Flow

Request permissions on first launch before starting the camera:

```dart
// In main.dart or a splash screen, before HomeScreen:
import 'package:permission_handler/permission_handler.dart';

Future<void> requestPermissions() async {
  final statuses = await [
    Permission.camera,
    Permission.storage, // Android <13
    Permission.photos,  // Android 13+
    Permission.videos,  // Android 13+
  ].request();

  final denied = statuses.values.where((s) => s.isDenied || s.isPermanentlyDenied);
  if (denied.isNotEmpty) {
    // Show dialog explaining why permissions are needed
    // openAppSettings() if permanently denied
  }
}
```

---

## 12. main.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/ui/home_screen.dart';
import 'features/transfer/ping_server.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Start ping ack server immediately
  final pingServer = PingServer();
  await pingServer.start();

  runApp(
    ProviderScope(
      child: const GestureBeamApp(),
    ),
  );
}

class GestureBeamApp extends StatelessWidget {
  const GestureBeamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GestureBeam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFF03DAC6),
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
```

---

## 13. MediaPipe Model Asset

Download the gesture recognizer model bundle from Google:
```
https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/latest/gesture_recognizer.task
```

Place it at `assets/models/gesture_recognizer.task`.

Register in pubspec.yaml:
```yaml
flutter:
  assets:
    - assets/models/gesture_recognizer.task
    - assets/animations/grab.json
    - assets/animations/release.json
    - assets/animations/transfer_success.json
```

The `hand_detection` package automatically loads this asset by path — pass the asset path in the `HandDetectorIsolate.spawn()` call if the package requires it. Check the package's README for the exact parameter name; it varies between versions.

---

## 14. Known Pitfalls & Solutions

| Problem | Solution |
|---|---|
| mDNS discovery not finding desktop | Ensure router has AP isolation OFF. Test with real device, not emulator. Service name must end with `.` |
| `CHANGE_WIFI_MULTICAST_STATE` warning | Required — without it, multicast packets are dropped by Android WiFi chip |
| Camera image format mismatch | `hand_detection` on Android expects YUV420 or JPEG. Use `ImageFormatGroup.yuv420` in CameraController |
| Gesture fires immediately (too sensitive) | Increase debounce from 15 to 20 frames, or raise confidence threshold to 0.85 |
| Upload fails on large files | Increase `sendTimeout` in Dio BaseOptions. Consider chunked streaming for files >50MB |
| File picker returns null on Android 13 | Use `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO` separately — not `READ_EXTERNAL_STORAGE` |
| `usesCleartextTraffic` rejected | Add a `network_security_config.xml` that allows cleartext for LAN ranges only |

---

## 15. Testing Checklist

Before calling this done, verify:
- [ ] Camera preview renders on real device (not emulator)
- [ ] `Closed_Fist` gesture recognized reliably under normal indoor lighting
- [ ] `Open_Palm` gesture recognized reliably
- [ ] File picker opens on palm detection
- [ ] mDNS discovers desktop within 5 seconds on same WiFi
- [ ] Handshake POST reaches desktop and returns `accepted: true`
- [ ] File upload progress updates smoothly in UI
- [ ] Upload completes and SuccessState shows
- [ ] App returns to IdleState after 3 seconds
- [ ] No crash when permissions are denied
- [ ] No crash when WiFi is disconnected mid-transfer

---

## 16. What NOT to Build (Scope Limits)

- No TLS/HTTPS (plain HTTP is correct for v1 LAN transfer)
- No authentication or pairing PIN (trust all devices on same LAN)
- No multi-file grab (one file per gesture cycle)
- No background transfer (app must be in foreground)
- No iOS support in this agent — separate project
- No Bluetooth fallback — WiFi only

The Desktop agent (`AGENT_DESKTOP.md`) handles the receiver side. Both agents must agree on the protocol in Section 6 — do not deviate from it.
