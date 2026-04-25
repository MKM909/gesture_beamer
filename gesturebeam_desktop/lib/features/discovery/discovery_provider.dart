import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'mdns_advertisement.dart';

final discoveryProvider = Provider<MdnsAdvertisement>((ref) {
  final service = MdnsAdvertisement();
  ref.onDispose(() => service.stop());
  return service;
});
