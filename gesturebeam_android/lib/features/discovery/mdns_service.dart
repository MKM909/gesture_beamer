import 'dart:io';
import 'package:nsd/nsd.dart' as nsd;
import '../../core/models/peer_device.dart';
import '../../core/utils/network_utils.dart';
import '../../core/constants.dart';

class MdnsService {
  nsd.Discovery? _discovery;
  nsd.Registration? _registration;
  final Map<String, PeerDevice> _discovered = {};
  void Function(PeerDevice)? onDesktopFound;
  void Function()? onDesktopLost;
  bool _scanningFallback = false;

  PeerDevice? getBestPeer() => _discovered.values.firstOrNull;

  /// Register Android as a sender on the network
  Future<void> registerSelf({required String deviceName, required int port}) async {
    final serviceType = Platform.isAndroid ? '${AppConstants.mdnsServiceType}.' : AppConstants.mdnsServiceType;
    _registration = await nsd.register(nsd.Service(
      name: 'GestureBeam-Android-$deviceName',
      type: serviceType,
      port: port,
    ));
  }

  /// Scan for the desktop receiver
  Future<void> startDiscovery() async {
    final serviceType = Platform.isAndroid ? '${AppConstants.mdnsServiceType}.' : AppConstants.mdnsServiceType;
    _discovery = await nsd.startDiscovery(serviceType);
    _discovery!.addListener(() {
      for (final service in _discovery!.services) {
        if (service.name != null && service.name!.contains('Desktop')) {
          if (service.host != null && service.port != null) {
            final device = PeerDevice(
              name: service.name!,
              ip: service.host!,
              port: service.port!,
            );
            _discovered[device.ip] = device;
            onDesktopFound?.call(device);
          }
        }
      }
    });

    _startIpRangeFallback();
  }

  Future<void> _startIpRangeFallback() async {
    if (_scanningFallback) return;
    _scanningFallback = true;
    final localIp = await NetworkUtils.getLocalIpAddress();
    if (localIp == null) return;

    final prefix = localIp.substring(0, localIp.lastIndexOf('.') + 1);
    
    final futures = List.generate(254, (i) async {
      final candidate = '$prefix${i + 1}';
      if (candidate == localIp) return null;
      try {
        final socket = await Socket.connect(
          candidate, AppConstants.desktopPort,
          timeout: const Duration(milliseconds: 300),
        );
        await socket.close();
        return PeerDevice(name: 'Desktop (Fallback)', ip: candidate, port: AppConstants.desktopPort);
      } catch (_) {
        return null;
      }
    });

    final results = await Future.wait(futures);
    for (final result in results) {
      if (result != null) {
        _discovered[result.ip] = result;
        onDesktopFound?.call(result);
        break; // Stop after first success
      }
    }
  }

  Future<void> stopDiscovery() async {
    if (_discovery != null) {
      await nsd.stopDiscovery(_discovery!);
    }
  }

  Future<void> dispose() async {
    if (_discovery != null) {
      await nsd.stopDiscovery(_discovery!);
      _discovery = null;
    }
    if (_registration != null) {
      await nsd.unregister(_registration!);
      _registration = null;
    }
  }
}
