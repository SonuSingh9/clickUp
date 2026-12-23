import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'illustrations.dart';
import 'motion.dart';

/// Shown while the stored session is checked: breathing logo on a soft gradient.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin, LoopingAnimation {
  @override
  Duration get loopDuration => const Duration(milliseconds: 1300);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: loop,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(loop.value);
              return Stack(alignment: Alignment.center, children: [
                Container(
                  width: 96 + 26 * t,
                  height: 96 + 26 * t,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.brand.withValues(alpha: 0.10 * (1 - t) + 0.04)),
                ),
                Transform.scale(scale: 0.96 + 0.06 * t, child: child),
              ]);
            },
            child: const AppLogo(size: 68, glow: true),
          ),
          const SizedBox(height: 28),
          FadeSlideIn(
            delay: const Duration(milliseconds: 150),
            child: Text(kAppName, style: context.text.headlineSmall),
          ),
          const SizedBox(height: 6),
          FadeSlideIn(
            delay: const Duration(milliseconds: 260),
            child: Text('Getting your workspace ready…', style: TextStyle(color: context.muted)),
          ),
        ]),
      ),
    );
  }
}
