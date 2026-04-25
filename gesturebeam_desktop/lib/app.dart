import 'package:flutter/material.dart';
import 'features/ui/receiver_screen.dart';

class GestureBeamDesktopApp extends StatelessWidget {
  const GestureBeamDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GestureBeam Desktop',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFF03DAC6),
        ),
      ),
      home: const ReceiverScreen(),
    );
  }
}
