import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/theme.dart';

// Food cut out of its background, drawn bigger than the card it sits on so
// it spills over the top edge. Used on Home's promo cards.

/// The cutout for a kitchen's kind of food, or the next in turn.
String popFoodFor(DishKind? kind, int i) => switch (kind) {
  DishKind.burger => 'assets/pop/burger.webp',
  DishKind.chicken => 'assets/pop/chicken_bucket.webp',
  DishKind.bakery || DishKind.drink => 'assets/pop/breakfast_bowl.webp',
  DishKind.pizza => 'assets/pop/pizza_drip.webp',
  _ => _rest[i % _rest.length],
};

/// What the food floats over: DumaBuy orange, and a warm yellow. Both carry
/// black text.
const popColors = [Sw.accent, Color(0xFFFFC23D)];

const _rest = [
  'assets/pop/cheeseburger.webp',
  'assets/pop/pizza_flying.webp',
  'assets/pop/chicken_bites.webp',
  'assets/pop/pizza_slice.webp',
];

/// A cutout that floats: it bobs a few pixels and tilts a touch, slowly.
/// Holds still when the user has reduced motion on.
class PopFood extends StatefulWidget {
  const PopFood(this.asset, {super.key, this.phase = 0});
  final String asset;

  /// Offsets the bob so neighbouring cards don't move in step.
  final double phase;

  @override
  State<PopFood> createState() => _PopFoodState();
}

class _PopFoodState extends State<PopFood> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.value = widget.phase % 1;
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget picture([Color? tint]) => Image.asset(
      widget.asset,
      fit: BoxFit.contain,
      cacheWidth: 720,
      color: tint,
      // A missing file leaves the card plain rather than showing an error.
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    // The food over its own blurred outline, as soft as a KitchenLogo's
    // shadow. The boundary keeps the blur from being redrawn on every bob.
    final food = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: const Offset(0, 6),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 8,
                sigmaY: 8,
                tileMode: TileMode.decal,
              ),
              child: picture(Colors.black.withValues(alpha: 0.28)),
            ),
          ),
          picture(),
        ],
      ),
    );
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        child: food,
        builder: (_, child) {
          final t = Curves.easeInOutSine.transform(_c.value);
          return Transform.translate(
            offset: Offset(0, -4 + 8 * t),
            child: Transform.rotate(angle: -0.02 + 0.04 * t, child: child),
          );
        },
      ),
    );
  }
}
