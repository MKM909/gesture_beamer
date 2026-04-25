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
