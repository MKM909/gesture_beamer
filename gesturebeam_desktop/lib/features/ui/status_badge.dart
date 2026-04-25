import 'package:flutter/material.dart';
import '../../core/constants.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 20, right: 20,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'mDNS Port ${AppConstants.desktopPort}',
          style: const TextStyle(color: Colors.white70),
        ),
      ),
    );
  }
}
