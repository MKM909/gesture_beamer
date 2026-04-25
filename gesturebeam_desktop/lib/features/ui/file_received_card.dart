import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:open_filex/open_filex.dart';

class FileReceivedCard extends StatelessWidget {
  final String fileName;
  final String savedPath;
  
  const FileReceivedCard({
    super.key,
    required this.fileName,
    required this.savedPath,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lottie.asset('assets/animations/received.json', width: 300, height: 300, repeat: false),
          const Text('Saved!',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.greenAccent),
          ),
          const SizedBox(height: 10),
          Text(fileName,
            style: const TextStyle(fontSize: 18, color: Colors.white70),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              OpenFilex.open(savedPath);
            },
            icon: const Icon(Icons.folder_open),
            label: const Text('Open File'),
          ),
        ],
      ),
    );
  }
}
