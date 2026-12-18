import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/pop_food.dart';
import '../widgets/ui.dart';
import 'cart.dart';
import 'restaurant.dart';

// Home feed pieces carried over from the SWIVT web prototype: a promo
// carousel, quick picks, and restaurants two to a row.

// ───────────────────────────────────────────────────────────── Promos

/// Live promo codes, one per slide. Swipes by hand, and moves on by itself
/// every few seconds unless the user is touching it or has reduced motion on.
class PromoCarousel extends StatefulWidget {
  const PromoCarousel({super.key});
  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  final _pages = PageController(viewportFraction: 0.9);
  Timer? _auto;
  int _page = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restart();
  }

  void _restart() {
    _auto?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pages.hasClients) return;
      final n = _live(context.act).length;
      if (n < 2) return;
      _pages.animateToPage((_page + 1) % n, duration: Sw.slow, curve: Sw.ease);
    });
  }

  List<Coupon> _live(AppStore s) => s.coupons.where((c) => !c.expired).toList();

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final promos = _live(context.store);
    if (promos.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: 172 + _popRise,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              // Hold the timer while a finger is on it.
              if (n is ScrollStartNotification && n.dragDetails != null) {
                _auto?.cancel();
              } else if (n is ScrollEndNotification) {
                _restart();
              }
              return false;
            },
            child: PageView.builder(
              controller: _pages,
              padEnds: false,
              itemCount: promos.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.only(
                  left: i == 0 ? Sw.pad : 6,
                  right: i == promos.length - 1 ? Sw.pad : 6,
                ),
                child: _PromoSlide(promos[i], index: i),
              ),
            ),
          ),
        ),
        if (promos.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              for (var i = 0; i < promos.length; i++)
                AnimatedContainer(
                  duration: Sw.med,
                  curve: Sw.ease,
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page ? Sw.accent : Sw.text4,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The offer in a few words, set big: the full terms are on the Offers tab.
String _headline(Coupon c) => switch (c.type) {
  CouponType.percent => '${c.value}% off',
  CouponType.flat => '${mk(c.value)} off',
  CouponType.freeDelivery => 'Free delivery',
};

/// How far the food rises above the top of a promo card.
const _popRise = 34.0;

/// Card colours, in turn: DumaBuy orange, then a warm yellow. Both carry
/// black text.
const _promoColors = [Sw.accent, Color(0xFFFFC23D)];

class _PromoSlide extends StatelessWidget {
  const _PromoSlide(this.c, {required this.index});
  final Coupon c;
  final int index;

  @override
  Widget build(BuildContext context) {
    final days = c.expires.difference(DateTime.now()).inDays;
    final ends = days <= 0
        ? 'Ends today'
        : days == 1
        ? 'Ends tomorrow'
        : '$days days left';
    const ink = Sw.onAccent;
    return Semantics(
      button: true,
      label: '${c.title}. Code ${c.code}. $ends',
      excludeSemantics: true,
      child: PressScale(
        scale: 0.98,
        child: GestureDetector(
          onTap: () => go(context, const CouponsScreen()),
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              clipBehavior: Clip.none,
              children: [
                // The card itself sits below a strip of headroom that the
                // food rises into.
                Positioned.fill(
                  top: _popRise,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _promoColors[index % _promoColors.length],
                      borderRadius: BorderRadius.circular(Sw.rCard),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 0, 16),
                      child: FractionallySizedBox(
                        widthFactor: 0.54,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              spacing: 8,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ink,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    c.code,
                                    style: T.meta.fig.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    ends,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.meta.fig.copyWith(
                                      color: ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _headline(c),
                                maxLines: 1,
                                style: T.heading.copyWith(
                                  fontSize: 24,
                                  height: 1.15,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'On orders over ${mk(c.minSpend)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.meta.fig.tint(
                                ink.withValues(alpha: 0.7),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              height: 32,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Center(
                                widthFactor: 1,
                                child: Text(
                                  'Get offer',
                                  style: T.small.copyWith(
                                    color: ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // The food: taller than the card, so its top breaks out.
                Positioned(
                  top: 0,
                  bottom: 6,
                  right: -10,
                  width: box.maxWidth * 0.48,
                  child: PopFood(popFoodFor(c, index), phase: index * 0.37),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A promo code set like a keycap, so it reads as something you type.
class CodeCap extends StatelessWidget {
  const CodeCap(this.code, {super.key});
  final String code;
  @override
  // Frosted orange glass: what's behind shows through, blurred.
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Sw.accent.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          code,
          style: T.meta.fig.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────────────────────────────────────────── Quick picks

/// Popular dishes from kitchens that are open now, a tap away from the cart.
class QuickPicks extends StatelessWidget {
  const QuickPicks({super.key});

  /// One dish per kitchen and no photo twice, so the row reads as variety.
  static List<MenuItem> picks() {
    final kitchens = <String>{};
    final photos = <String>{};
    return [
      for (final m in menu)
        if (m.popular &&
            m.available &&
            restaurantById(m.restaurantId).open &&
            kitchens.add(m.restaurantId) &&
            photos.add(foodPhoto(m.kind, m.seed)))
          m,
    ].take(10).toList();
  }

  @override
  Widget build(BuildContext context) => PopularRow(picks());
}

/// Up to [count] dishes from [kitchens] that are open, taking turns between
/// them with each one's popular dishes first. Skips what [QuickPicks] already
/// shows, and repeats a photo only when there is nothing else left.
List<MenuItem> dishesFrom(List<Restaurant> kitchens, {required int count}) {
  final shown = {for (final m in QuickPicks.picks()) m.id};
  final left = [
    for (final r in kitchens)
      if (r.open)
        [
          for (final popular in [true, false])
            for (final m in menu)
              if (m.restaurantId == r.id &&
                  m.popular == popular &&
                  m.available &&
                  !shown.contains(m.id))
                m,
        ],
  ];
  // By kind and seed, as each upload has its own link even for one picture.
  String photo(MenuItem m) => foodPhoto(m.kind, m.seed);
  final photos = <String>{};
  final out = <MenuItem>[];
  for (final repeats in [false, true]) {
    var added = true;
    while (added) {
      added = false;
      for (final dishes in left) {
        if (out.length >= count) return out;
        final i = dishes.indexWhere(
          (m) => repeats || !photos.contains(photo(m)),
        );
        if (i < 0) continue;
        final m = dishes.removeAt(i);
        photos.add(photo(m));
        out.add(m);
        added = true;
      }
    }
  }
  return out;
}

/// Dishes in a sideways row; tap one to choose options and add it.
class DishRow extends StatelessWidget {
  const DishRow(
    this.items, {
    super.key,
    this.inset = Sw.pad,
    this.showKitchen = true,
  });
  final List<MenuItem> items;

  /// Name the kitchen under each dish; off on a kitchen's own page.
  final bool showKitchen;

  /// Side padding. Inside an already padded page pass 0; the row is not
  /// clipped, so it still scrolls out to the screen edge.
  final double inset;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 178,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: inset == 0 ? Clip.none : Clip.hardEdge,
        padding: EdgeInsets.symmetric(horizontal: inset),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => FadeRise(
          index: i,
          child: _Pick(items[i], showKitchen: showKitchen),
        ),
      ),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick(this.m, {required this.showKitchen});
  final MenuItem m;
  final bool showKitchen;

  @override
  Widget build(BuildContext context) {
    final qty = context.store.qtyOf(m.id);
    return SizedBox(
      width: 136,
      child: Semantics(
        button: true,
        label:
            '${m.name}, ${mk(m.price)}, from ${restaurantById(m.restaurantId).name}',
        excludeSemantics: true,
        child: PressScale(
          scale: 0.96,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openItemSheet(context, m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    PlateArt(
                      kind: m.kind,
                      image: m.image,
                      seed: m.seed,
                      height: 108,
                      radius: Sw.rControl,
                    ),
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: AnimatedContainer(
                        duration: Sw.fast,
                        height: 28,
                        constraints: const BoxConstraints(minWidth: 28),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: qty > 0
                              ? Sw.accent
                              : Sw.bg.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: qty > 0
                            ? Text(
                                '$qty',
                                style: T.meta.fig.copyWith(
                                  color: Sw.onAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : Icon(Icons.add_rounded, size: 18, color: Sw.text),
                      ),
                    ),
                    if (m.dealPercent > 0)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Sw.bg.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '−${m.dealPercent}%',
                            style: T.meta.fig.copyWith(
                              color: Sw.accentInk,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  m.name,
                  style: T.small.medium.tint(Sw.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  showKitchen
                      ? '${mk(m.price)} · ${restaurantById(m.restaurantId).name}'
                      : mk(m.price),
                  style: T.meta.fig,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Popular dishes as big cards: time and delivery on top, the name in
/// alternating weights, the price, the dish on a round plate breaking out on
/// the right, and a cart button. A dish on discount also shows its offer;
/// the rest show where it's from, so no card claims a deal it doesn't have.
class PopularRow extends StatelessWidget {
  const PopularRow(this.items, {super.key});
  final List<MenuItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 236,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) =>
            FadeRise(index: i, child: _PopularCard(items[i])),
      ),
    );
  }
}

class _PopularCard extends StatelessWidget {
  const _PopularCard(this.m);
  final MenuItem m;

  static const _plate = 150.0;

  @override
  Widget build(BuildContext context) {
    final r = restaurantById(m.restaurantId);
    final qty = context.store.qtyOf(m.id);
    final free = r.deliveryFee == 0;
    final words = m.name.split(' ');
    return Semantics(
      button: true,
      label: [
        m.name,
        mk(m.price),
        if (m.dealPercent > 0) '${m.dealPercent}% off',
        'from ${r.name}',
      ].join(', '),
      excludeSemantics: true,
      child: PressScale(
        scale: 0.97,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openItemSheet(context, m),
          child: Container(
            width: 272,
            decoration: BoxDecoration(
              color: Sw.surface1,
              borderRadius: BorderRadius.circular(Sw.rCard + 4),
              border: Border.all(color: Sw.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                // The plate, half off the right edge.
                Positioned(
                  right: -38,
                  top: 64,
                  child: Container(
                    width: _plate,
                    height: _plate,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Sw.surface1,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: PlateArt(
                        kind: m.kind,
                        image: m.image,
                        seed: m.seed,
                        height: _plate,
                        width: _plate,
                      ),
                    ),
                  ),
                ),
                // A tag riding on the plate's rim.
                Positioned(
                  right: 70,
                  top: 70,
                  child: _RimTag(icon: Icons.star_rounded, text: r.ratingLabel),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: Sw.text,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: Sw.bg,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${r.etaMin}–${r.etaMax} min',
                                  style: T.meta.fig.copyWith(
                                    color: Sw.bg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.delivery_dining_outlined,
                            size: 16,
                            color: free ? Sw.success : Sw.text3,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              free ? 'Free delivery' : mk(r.deliveryFee),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.meta.fig.tint(
                                free ? Sw.success : Sw.text3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Name in alternating weights, as in the reference.
                      SizedBox(
                        width: 140,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              for (final (i, w) in words.indexed)
                                TextSpan(
                                  text: i == words.length - 1 ? w : '$w ',
                                  style: TextStyle(
                                    fontWeight: i.isEven
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: i.isEven ? Sw.text : Sw.text3,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: T.heading.copyWith(fontSize: 18, height: 1.2),
                        ),
                      ),
                      const Spacer(),
                      // The old price on its own line, clear of the plate.
                      if (m.wasPrice != null)
                        Text(
                          mk(m.wasPrice!),
                          style: T.meta.fig.copyWith(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'MK ',
                              style: T.meta.fig.copyWith(
                                color: Sw.accentInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(
                              text: mk(m.price).replaceFirst('MK ', ''),
                              style: T.heading.fig.copyWith(fontSize: 22),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // The offer, when there is one; else the kitchen. The
                      // cart button sits at the end either way.
                      // Frosted, so the plate shows through where it
                      // passes behind.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                          child: Container(
                            height: 52,
                            padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
                            decoration: BoxDecoration(
                              color: Sw.surface2.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Sw.line),
                            ),
                            child: Row(
                              children: [
                                if (m.dealPercent > 0) ...[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: Sw.surface1,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.discount_rounded,
                                      size: 19,
                                      color: Sw.accentInk,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ] else ...[
                                  KitchenLogo(r, size: 40, ring: 0),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.dealPercent > 0
                                            ? 'Special offer'
                                            : 'From',
                                        style: T.meta.copyWith(fontSize: 11),
                                      ),
                                      Text(
                                        m.dealPercent > 0
                                            ? '${m.dealPercent}% off'
                                            : r.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: T.label.copyWith(fontSize: 14),
                                      ),
                                    ],
                                  ),
                                ),
                                AnimatedContainer(
                                  duration: Sw.fast,
                                  width: 44,
                                  height: 44,
                                  decoration: const BoxDecoration(
                                    color: Sw.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: qty > 0
                                      ? Text(
                                          '$qty',
                                          style: T.label.fig.copyWith(
                                            color: Sw.onAccent,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.add_shopping_cart_rounded,
                                          size: 20,
                                          color: Sw.onAccent,
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small frosted label sitting on a plate's rim.
class _RimTag extends StatelessWidget {
  const _RimTag({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: Sw.surface1.withValues(alpha: 0.7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: Sw.star),
            const SizedBox(width: 3),
            Text(text, style: T.meta.fig.medium.tint(Sw.text)),
          ],
        ),
      ),
    ),
  );
}

// ───────────────────────────────────────────────────────────── Brands

/// The big names with a logo, side by side: logo on a white card, then the
/// name, rating and time. Tap one to open it.
class BrandRow extends StatelessWidget {
  const BrandRow({super.key});

  @override
  Widget build(BuildContext context) {
    final brands = restaurants.where((r) => r.logo != null).toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    if (brands.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final r in brands) _BrandCard(r)],
      ),
    );
  }
}

class _BrandCard extends StatelessWidget {
  const _BrandCard(this.r);
  final Restaurant r;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${r.name}, ${r.ratingLabel} stars, ${r.eta}',
      excludeSemantics: true,
      child: PressScale(
        child: GestureDetector(
          onTap: () => go(context, RestaurantScreen(restaurant: r)),
          child: SizedBox(
            width: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 96,
                  width: 112,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: r.logoBg ?? Colors.white,
                    borderRadius: BorderRadius.circular(Sw.rCard - 6),
                    border: Border.all(color: Sw.line),
                  ),
                  child: Image(image: photoFrom(r.logo!), fit: BoxFit.contain),
                ),
                const SizedBox(height: 8),
                Text(
                  r.name,
                  style: T.label.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.star_rounded, size: 13, color: Sw.star),
                    const SizedBox(width: 2),
                    Text(r.ratingLabel, style: T.meta.fig.medium.tint(Sw.text)),
                    Flexible(
                      child: Text(
                        ' · ${r.eta}',
                        style: T.meta.fig,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── Grid

/// Restaurants two to a row, then any [dishes]. Each row takes the height of its taller tile,
/// so larger text sizes never clip.
class RestaurantGrid extends StatelessWidget {
  const RestaurantGrid(
    this.list, {
    super.key,
    this.dishFor = const {},
    this.dishes = const [],
    this.keyPrefix = '',
    this.inset = Sw.pad,
  });
  final List<Restaurant> list;
  final Map<String, MenuItem> dishFor;
  final List<MenuItem> dishes;
  final String keyPrefix;

  /// Side padding; 0 inside an already padded page.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final count = list.length + dishes.length;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Column(
        children: [
          for (var i = 0; i < count; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(i)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: i + 1 < count
                          ? _tile(i + 1)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(int i) {
    if (i >= list.length) {
      final m = dishes[i - list.length];
      return FadeRise(
        key: ValueKey('${keyPrefix}dish_${m.id}'),
        index: i,
        child: DishTile(m),
      );
    }
    final r = list[i];
    return FadeRise(
      key: ValueKey('$keyPrefix${r.id}'),
      index: i,
      child: RestaurantTile(r, dish: dishFor[r.id]),
    );
  }
}

/// A restaurant in half the width: photo, name, rating, time and fee.
class RestaurantTile extends StatelessWidget {
  const RestaurantTile(this.r, {super.key, this.dish});
  final Restaurant r;
  final MenuItem? dish;

  @override
  Widget build(BuildContext context) {
    final fav = context.store.isFavourite(r.id);
    final free = r.deliveryFee == 0;
    // The card grows into the restaurant page and shrinks back into place
    // on the way out (evens' OpenContainer). The press shrink lives inside
    // the container: OpenContainer measures the card with its transforms,
    // so a shrunk card would be laid out too small for the first frames and
    // overflow at the bottom.
    return OpenContainer<void>(
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      transitionType: ContainerTransitionType.fadeThrough,
      // The card's own colour and border are drawn inside, so they shrink
      // with it on press.
      closedColor: Colors.transparent,
      openColor: Sw.bg,
      middleColor: Sw.bg,
      closedElevation: 0,
      openElevation: 0,
      closedShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Sw.rCard - 4),
      ),
      openBuilder: (_, _) => RestaurantScreen(restaurant: r, openItem: dish),
      closedBuilder: (context, open) => PressScale(
        child: Material(
          color: Sw.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Sw.rCard - 4),
            side: BorderSide(color: Sw.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    PlateArt(
                      kind: r.kind,
                      image: r.cover,
                      seed: r.seed,
                      height: 116,
                      dim: !r.open,
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: RoundIcon(
                        fav
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 32,
                        onImage: true,
                        tooltip: fav
                            ? 'Remove from favourites'
                            : 'Save to favourites',
                        color: fav ? Sw.accent : Colors.white,
                        onTap: () => context.act.toggleFavourite(r.id),
                      ),
                    ),
                    // A brand's logo on its photo, known at a glance.
                    if (r.logo != null)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: KitchenLogo(r, size: 46, ring: 2.5),
                      ),
                    if (!r.open)
                      Positioned(
                        left: 8,
                        top: r.logo != null ? 8 : null,
                        bottom: r.logo != null ? null : 8,
                        child: _Tag('Opens ${r.opens}'),
                      )
                    else if (r.isNew)
                      const Positioned(left: 8, top: 8, child: _Tag('New')),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The badge rides the end of the name, even when it
                      // wraps onto a second line.
                      Text.rich(
                        TextSpan(
                          text: r.name,
                          children: [
                            if (showVerifiedBadge && r.verified)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    size: 14,
                                    color: Sw.accentInk,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        style: T.label.copyWith(fontSize: 14),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star_rounded, size: 14, color: Sw.star),
                          const SizedBox(width: 2),
                          Text(
                            r.ratingLabel,
                            style: T.meta.fig.medium.tint(Sw.text),
                          ),
                          Flexible(
                            child: Text(
                              ' · ${r.eta}',
                              style: T.meta.fig,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (dish != null)
                        Text(
                          '${dish!.name} · ${mk(dish!.price)}',
                          style: T.meta.fig.medium.tint(Sw.accentInk),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      else
                        Text(
                          free
                              ? 'Free delivery'
                              : '${mk(r.deliveryFee)} delivery',
                          style: T.meta.fig.tint(free ? Sw.success : Sw.text3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A dish in half the width, shaped like [RestaurantTile]: photo with the
/// kitchen's logo, name, price and where it's from. Tap to add it.
class DishTile extends StatelessWidget {
  const DishTile(this.m, {super.key});
  final MenuItem m;

  @override
  Widget build(BuildContext context) {
    final r = restaurantById(m.restaurantId);
    final qty = context.store.qtyOf(m.id);
    return Semantics(
      button: true,
      label: [
        m.name,
        mk(m.price),
        if (m.dealPercent > 0) '${m.dealPercent}% off',
        'from ${r.name}',
        if (qty > 0) '$qty in cart',
      ].join(', '),
      excludeSemantics: true,
      onTap: () => openItemSheet(context, m),
      child: PressScale(
        child: Material(
          color: Sw.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Sw.rCard - 4),
            side: BorderSide(color: Sw.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openItemSheet(context, m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    PlateArt(
                      kind: m.kind,
                      image: m.image,
                      seed: m.seed,
                      height: 116,
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: KitchenLogo(r, size: 34, ring: 2),
                    ),
                    if (m.dealPercent > 0)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: _Tag('${m.dealPercent}% off'),
                      ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: Sw.accent,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: qty > 0
                            ? Text(
                                '$qty',
                                style: T.label.fig.copyWith(
                                  fontSize: 14,
                                  color: Sw.onAccent,
                                ),
                              )
                            : const Icon(
                                Icons.add_rounded,
                                size: 20,
                                color: Sw.onAccent,
                              ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        style: T.label.copyWith(fontSize: 14),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mk(m.price),
                        style: T.meta.fig.medium.tint(Sw.accentInk),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'From ${r.name}',
                        style: T.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: T.meta.copyWith(fontWeight: FontWeight.w500, color: Colors.white),
    ),
  );
}
