import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/stage_background.dart';
import 'setup_screen.dart';

class TitleScreen extends ConsumerWidget {
  const TitleScreen({super.key});

  void _start(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _start(context),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const StageBackground(),
            Container(color: Colors.black.withOpacity(0.35)),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.rotate(
                        angle: -0.05,
                        child: Column(
                          children: [
                            ShaderMask(
                              shaderCallback: (r) => const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFFFF59D), AppColors.gold, Color(0xFFFF6D00)],
                              ).createShader(r),
                              child: FittedBox(
                                child: Text(
                                  '議論ファイター',
                                  style: TextStyle(
                                    fontSize: 80,
                                    fontWeight: FontWeight.w900,
                                    fontStyle: FontStyle.italic,
                                    color: Colors.white,
                                    shadows: outlineShadows(color: const Color(0xFF7A0000), width: 4),
                                  ),
                                ),
                              ),
                            ),
                            FittedBox(
                              child: Text(
                                'DEBATE FIGHTER',
                                style: arcadeText(size: 40, color: Colors.white, outline: 3, letterSpacing: 4),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 64),
                      const _Blink(child: _PressStart()),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: '設定',
                  icon: const Icon(Icons.settings, color: Colors.white70),
                  onPressed: () => showSettingsDialog(context),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(judgeModeLabel(ref), style: const TextStyle(fontSize: 12, color: Colors.white54)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PressStart extends StatelessWidget {
  const _PressStart();

  @override
  Widget build(BuildContext context) =>
      Text('PRESS START', style: arcadeText(size: 30, color: AppColors.gold, outline: 3, letterSpacing: 3));
}

/// 点滅させる。
class _Blink extends StatefulWidget {
  const _Blink({required this.child});
  final Widget child;

  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Opacity(opacity: _c.value < 0.6 ? 1 : 0.15, child: child),
      );
}
