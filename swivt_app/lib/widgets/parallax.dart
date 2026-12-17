import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'ui.dart';

/// Height of [HeroBar] below the status bar.
const heroBarHeight = 56.0;

/// The scroll offset of [controller], or 0 before it is attached.
double scrollOffsetOf(ScrollController controller) =>
    controller.hasClients && controller.positions.length == 1
    ? controller.offset
    : 0;

/// A hero picture at the top of a scrolling page. As the page scrolls, the
/// picture drifts at [factor] of the scroll speed inside its own frame, so it
/// seems to sit further back than the content; its last stretch fades into
/// the page, so there is no hard edge between the picture and what follows.
class ParallaxHero extends StatelessWidget {
  const ParallaxHero({
    super.key,
    required this.controller,
    required this.height,
    required this.child,
    this.factor = 0.5,
    this.fade = true,
    this.fadeBottom = true,
    this.radius = 0,
  });

  final ScrollController controller;
  final double height;
  final Widget child;
  final double factor;
  final bool fade;

  /// Whether the bottom melts into the page. Off when something frosted
  /// sits over the bottom edge instead; the top shade stays either way.
  final bool fadeBottom;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: controller,
              builder: (_, picture) {
                final o = still
                    ? 0.0
                    : math.max(0.0, scrollOffsetOf(controller));
                return Transform.translate(
                  offset: Offset(0, o * factor),
                  child: picture,
                );
              },
              child: child,
            ),
            // The shades stay put while the picture moves under them: a
            // light one at the top keeps the bar's buttons readable, and the
            // bottom always melts into the page.
            if (fade)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.22, 0.7, 0.9, 1],
                    colors: [
                      Colors.black.withValues(alpha: 0.28),
                      Colors.transparent,
                      Colors.transparent,
                      Sw.bg.withValues(alpha: fadeBottom ? 0.6 : 0),
                      Sw.bg.withValues(alpha: fadeBottom ? 1 : 0),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The bar that floats over a [ParallaxHero]. It never scrolls: it is clear
/// over the picture, turns solid when the page's own title reaches it, and
/// its title rises in step as the page title slides underneath, so the name
/// is never on screen twice, nor missing.
class HeroBar extends StatelessWidget {
  const HeroBar({
    super.key,
    required this.controller,
    required this.title,
    required this.titleAt,
    this.titleHeight = 30,
    this.actions,
    this.leading,
  });

  final ScrollController controller;
  final String title;

  /// The scroll offset at which the page's title reaches the bar's bottom.
  final double titleAt;
  final double titleHeight;

  /// Buttons on the right; `onImage` is true while the bar is clear.
  final List<Widget> Function(bool onImage)? actions;

  /// Shown before the title as it rises in, such as a logo.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final p = ((scrollOffsetOf(controller) - titleAt) / titleHeight).clamp(
          0.0,
          1.0,
        );
        final solid = p > 0;
        return AnimatedContainer(
          duration: Sw.fast,
          curve: Sw.ease,
          height: top + heroBarHeight,
          padding: EdgeInsets.fromLTRB(16, top + 6, 16, 6),
          decoration: BoxDecoration(
            color: solid ? Sw.bg : Sw.bg.withValues(alpha: 0),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(Sw.rBar),
            ),
            border: Border.all(
              color: p >= 1 ? Sw.line : Sw.line.withValues(alpha: 0),
            ),
          ),
          child: Row(
            children: [
              BackChip(onImage: !solid),
              const SizedBox(width: 12),
              Expanded(
                child: Opacity(
                  opacity: p,
                  child: Transform.translate(
                    offset: Offset(0, (1 - p) * 14),
                    child: Row(
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.label.copyWith(
                              fontSize: 15.5,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (actions != null) ...[
                const SizedBox(width: 8),
                ...actions!(!solid),
              ],
            ],
          ),
        );
      },
    );
  }
}
