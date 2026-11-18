import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_theme.dart';
import 'screens/title_screen.dart';

void main() {
  runApp(const ProviderScope(child: GironFighterApp()));
}

class GironFighterApp extends StatelessWidget {
  const GironFighterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '議論ファイター',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const TitleScreen(),
    );
  }
}
