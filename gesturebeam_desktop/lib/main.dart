import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  
  WindowOptions windowOptions = const WindowOptions(
    size: Size(800, 600),
    center: true,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.normal,
  );
  
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  await _prewarmLottie();

  runApp(
    const ProviderScope(
      child: GestureBeamDesktopApp(),
    ),
  );
}

Future<void> _prewarmLottie() async {
  await Future.wait([
    precacheLottieAnimation('assets/animations/waiting.json'),
    precacheLottieAnimation('assets/animations/catching.json'),
    precacheLottieAnimation('assets/animations/received.json'),
  ]);
}

Future<void> precacheLottieAnimation(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  LottieComposition.fromByteData(data);
}
