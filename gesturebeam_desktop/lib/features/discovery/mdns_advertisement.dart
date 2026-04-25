import 'dart:io';
import 'package:nsd/nsd.dart' as nsd;

class MdnsAdvertisement {
  nsd.Registration? _registration;

  Future<void> start({required int port}) async {
    final hostname = Platform.localHostname;

    _registration = await nsd.register(nsd.Service(
      name: 'GestureBeam-Desktop-$hostname',
      type: '_gesturebeam._tcp',
      port: port,
    ));
    print('mDNS registered: GestureBeam-Desktop-$hostname on port $port');
  }

  Future<void> stop() async {
    if (_registration != null) {
      await nsd.unregister(_registration!);
      _registration = null;
    }
  }
}
