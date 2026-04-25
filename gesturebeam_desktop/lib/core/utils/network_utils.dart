import 'dart:io';

class NetworkUtils {
  static Future<String?> getLocalIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      
      // Try common private ranges in order of preference
      final privateRanges = ['192.168.', '10.', '172.'];
      
      for (final prefix in privateRanges) {
        for (final iface in interfaces) {
          for (final addr in iface.addresses) {
            if (!addr.isLoopback && addr.address.startsWith(prefix)) {
              return addr.address;
            }
          }
        }
      }
      
      // Ultimate fallback: any non-loopback IPv4
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (e) {
      print('Failed to get local IP: $e');
    }
    return null;
  }
  
  static Future<String> getDownloadsDirectory() async {
    if (Platform.isWindows) {
      return '${Platform.environment['USERPROFILE']}\\Downloads';
    } else if (Platform.isMacOS || Platform.isLinux) {
      return '${Platform.environment['HOME']}/Downloads';
    }
    return Directory.current.path;
  }

  static String sanitizeFilename(String raw) {
    final basename = raw.split('/').last.split('\\').last;
    return basename.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
  }
}

class SocketTuner {
  static void tune(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);

    try {
      socket.setRawOption(RawSocketOption.fromInt(
        RawSocketOption.levelSocket,
        0x1001, // SO_SNDBUF
        256 * 1024,
      ));
      socket.setRawOption(RawSocketOption.fromInt(
        RawSocketOption.levelSocket,
        0x1002, // SO_RCVBUF
        256 * 1024,
      ));
    } catch (_) {
      // Best-effort
    }
  }
}
