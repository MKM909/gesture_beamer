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
