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
}
