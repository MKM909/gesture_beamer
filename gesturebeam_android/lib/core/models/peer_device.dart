class PeerDevice {
  final String name;
  final String ip;
  final int port;

  const PeerDevice({required this.name, required this.ip, required this.port});

  bool get isValid => ip.isNotEmpty && port > 0;

  String get baseUrl => 'http://$ip:$port';
}
