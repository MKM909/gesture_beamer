import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class CatchAnimation extends StatelessWidget {
  final String senderName;
  final String fileName;

  const CatchAnimation({
    super.key,
    required this.senderName,
    required this.fileName,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lottie.asset('assets/animations/catching.json', width: 300, height: 300),
          const SizedBox(height: 20),
          Text('$senderName is sending:',
            style: const TextStyle(fontSize: 20, color: Colors.white70),
          ),
          Text(fileName,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 30),
          const Text('Open palm to accept',
            style: TextStyle(fontSize: 24, color: Colors.greenAccent),
          ),
        ],
      ),
    );
  }
}
