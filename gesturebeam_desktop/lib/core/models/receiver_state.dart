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
