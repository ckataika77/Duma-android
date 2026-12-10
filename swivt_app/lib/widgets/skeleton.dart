import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A soft light that sweeps across every [Bone] below it, so a loading
/// screen reads as one surface rather than many blinking boxes. Still for
/// people who asked for less motion.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Sw.surface2;
    final light = Color.lerp(Sw.surface2, Sw.text, Sw.isDark ? 0.06 : 0.5)!;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) {
          // The band travels from off the left edge to off the right.
          final x = -1.0 + 3.0 * _c.value;
          return LinearGradient(
            begin: Alignment(x - 1, -0.3),
            end: Alignment(x + 1, 0.3),
            colors: [base, light, base],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(bounds);
        },
        child: child,
      ),
    );
  }
}

/// A placeholder block in the shape of what is coming.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, required this.height, this.radius = 10});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Sw.surface2,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Home's feed while it loads: the promo card, a row of dishes and two
/// rows of restaurants, at their real sizes so nothing jumps when they land.
class HomeFeedSkeleton extends StatelessWidget {
  const HomeFeedSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget restaurant() => const Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Bone(height: 116, radius: 16),
          SizedBox(height: 10),
          Bone(width: 110, height: 14, radius: 6),
          SizedBox(height: 8),
          Bone(width: 80, height: 11, radius: 6),
        ],
      ),
    );
    return Semantics(
      label: 'Loading',
      child: ExcludeSemantics(
        child: Shimmer(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Bone(height: 172, radius: Sw.rCard),
                const SizedBox(height: 30),
                const Bone(width: 96, height: 12, radius: 6),
                const SizedBox(height: 14),
                const Row(
                  spacing: 7,
                  children: [
                    Bone(width: 72, height: 40, radius: 999),
                    Bone(width: 104, height: 40, radius: 999),
                    Bone(width: 128, height: 40, radius: 999),
                  ],
                ),
                const SizedBox(height: 30),
                const Bone(width: 140, height: 12, radius: 6),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  child: Row(
                    spacing: 12,
                    children: [
                      for (var i = 0; i < 3; i++)
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Bone(width: 136, height: 108, radius: 16),
                            SizedBox(height: 10),
                            Bone(width: 110, height: 13, radius: 6),
                            SizedBox(height: 8),
                            Bone(width: 70, height: 11, radius: 6),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                const Bone(width: 120, height: 12, radius: 6),
                const SizedBox(height: 14),
                for (var r = 0; r < 2; r++) ...[
                  Row(spacing: 12, children: [restaurant(), restaurant()]),
                  const SizedBox(height: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
