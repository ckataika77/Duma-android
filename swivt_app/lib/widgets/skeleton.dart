import 'package:flutter/material.dart';

import 'package:skeletonizer/skeletonizer.dart' as sk;

import '../theme/theme.dart';

/// A placeholder block in the shape of what is coming. Skeletonizer's
/// zone below draws and shimmers it.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, required this.height, this.radius = 10});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => sk.Bone(
    // With no width the bone fills its row, as a card would.
    width: width ?? double.infinity,
    height: height,
    borderRadius: BorderRadius.circular(radius),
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
        child: sk.Skeletonizer.zone(
          // The standard shimmer, in the theme's own greys.
          effect: sk.ShimmerEffect(
            baseColor: Color.lerp(
              Sw.surface2,
              Sw.text,
              Sw.isDark ? 0.04 : 0.07,
            )!,
            highlightColor: Color.lerp(
              Sw.surface2,
              Colors.white,
              Sw.isDark ? 0.1 : 0.6,
            )!,
            duration: const Duration(milliseconds: 1500),
          ),
          enableSwitchAnimation: true,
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
