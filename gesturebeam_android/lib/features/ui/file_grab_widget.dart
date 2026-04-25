import 'package:flutter/material.dart';

class FileGrabWidget extends StatelessWidget {
  final String fileName;
  final int fileBytes;

  const FileGrabWidget({
    super.key,
    required this.fileName,
    required this.fileBytes,
  });

  String get fileSizeFormatted {
    if (fileBytes < 1024) return '$fileBytes B';
    if (fileBytes < 1024 * 1024) return '${(fileBytes / 1024).toStringAsFixed(1)} KB';
    return '${(fileBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: Colors.blueAccent.withValues(alpha: 0.8),
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Colors.blueAccent,
            blurRadius: 20,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.insert_drive_file, color: Colors.white, size: 36),
            const SizedBox(height: 4),
            Text(
              fileName,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              fileSizeFormatted,
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}
