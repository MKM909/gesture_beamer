import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:carp_multicast_lock/carp_multicast_lock.dart';
import 'package:lottie/lottie.dart';
import 'features/transfer/ping_server.dart';
import 'features/discovery/discovery_provider.dart';
import 'features/discovery/mdns_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Acquire multicast lock FIRST
  try {
    final multicastLock = MulticastLock();
    await multicastLock.acquireMulticastLock();
  } catch (e) {
    debugPrint('MulticastLock Error: $e');
  }

  // Pre-warm Lottie animations
  await _prewarmLottie();

  // Request permissions
  await _requestPermissions();

  // Lock to portrait
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Start ping ack server immediately
  final pingServer = PingServer();
  await pingServer.start();

  // Start mDNS discovery BEFORE the UI even mounts
  final discoveryService = MdnsService();
  await discoveryService.startDiscovery(); // non-blocking, returns immediately

  runApp(
    ProviderScope(
      overrides: [
        discoveryProvider.overrideWithValue(discoveryService),
      ],
      child: const GestureBeamApp(),
    ),
  );
}

Future<void> _prewarmLottie() async {
  await Future.wait([
    precacheLottieAnimation('assets/animations/grab.json'),
    precacheLottieAnimation('assets/animations/release.json'),
    precacheLottieAnimation('assets/animations/transfer_success.json'),
  ]);
}

Future<void> precacheLottieAnimation(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  LottieComposition.fromByteData(data); // warm the decoder cache
}

Future<void> _requestPermissions() async {
  final statuses = await [
    Permission.camera,
    Permission.storage, // Android <13
    Permission.photos,  // Android 13+
    Permission.videos,  // Android 13+
  ].request();

  final denied = statuses.values.where((s) => s.isDenied || s.isPermanentlyDenied);
  if (denied.isNotEmpty) {
    // Handling permission denial could go here
  }
}
