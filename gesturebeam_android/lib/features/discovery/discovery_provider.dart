import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'mdns_service.dart';

final discoveryProvider = Provider<MdnsService>((ref) {
  final service = MdnsService();
  ref.onDispose(() => service.dispose());
  return service;
});
