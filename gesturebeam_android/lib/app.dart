import 'package:flutter/material.dart';
import 'features/ui/home_screen.dart';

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
      ),
      home: const HomeScreen(),
    );
  }
}
