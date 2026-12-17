import 'package:flutter/material.dart';

import '../data/models.dart';

// Food cut out of its background, drawn bigger than the card it sits on so
// it spills over the top edge. Used on promo cards (Home, Offers).

/// The cutout for a promo. Fixed picks for the known codes, then the rest in
/// turn so two cards side by side never share a picture.
String popFoodFor(Coupon c, int i) => switch (c.code) {
  'DUMA20' => 'assets/pop/burger.webp',
  'FREEDEL' => 'assets/pop/chicken_bucket.webp',
  'LUNCH1500' => 'assets/pop/pizza_drip.webp',
  'WELCOME50' => 'assets/pop/breakfast_bowl.webp',
  _ => _rest[i % _rest.length],
};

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
    final image = Image.asset(
      widget.asset,
      fit: BoxFit.contain,
      cacheWidth: 720,
      // A missing file leaves the card plain rather than showing an error.
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        child: image,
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
