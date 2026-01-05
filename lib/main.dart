import 'package:flutter/material.dart';

import 'home/roku_remote_home.dart';

void main() {
  runApp(const RokuRemoteApp());
}

class RokuRemoteApp extends StatelessWidget {
  const RokuRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Roku SSDP Remote',
      theme: ThemeData(useMaterial3: true),
      home: const RokuRemoteHome(),
    );
  }
}
