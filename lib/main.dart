import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/terminal/view/connect_screen.dart';

void main() => runApp(const ProviderScope(child: SshMobileApp()));

class SshMobileApp extends StatelessWidget {
  const SshMobileApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SSH',
        theme: ThemeData(
          colorSchemeSeed: Colors.teal,
          brightness: Brightness.dark,
        ),
        home: const ConnectScreen(),
      );
}
