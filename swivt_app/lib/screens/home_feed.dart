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
import '../widgets/ui.dart';
import 'cart.dart';
import 'restaurant.dart';

// Home feed pieces carried over from the SWIVT web prototype: a promo
// carousel, quick picks, and restaurants two to a row.

// ───────────────────────────────────────────────────────────── Promos

/// Which picture sits behind each promo. The feast is the one hero shot;
/// the others reuse the food photos.
Widget _promoPicture(Coupon c, int i) => switch (c.code) {
  'DUMA20' => Image.asset(
    'assets/promo/feast.jpg',
    fit: BoxFit.cover,
    cacheWidth: 1000,
    errorBuilder: (_, _, _) => ColoredBox(color: Sw.surface2),
  ),
  'FREEDEL' => const PlateArt(kind: DishKind.burger, seed: 1),
  'LUNCH1500' => const PlateArt(kind: DishKind.nsima, seed: 0),
  _ => PlateArt(kind: DishKind.values[i % DishKind.values.length], seed: i),
};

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
          height: 172,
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
        : 'Ends in $days days';
    return Semantics(
      button: true,
      label: '${c.title}. Code ${c.code}. $ends',
      excludeSemantics: true,
      child: PressScale(
        scale: 0.98,
        child: Material(
          color: Sw.surface1,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Sw.rCard),
          ),
          child: InkWell(
            onTap: () => go(context, const CouponsScreen()),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _promoPicture(c, index),
                // A dark shelf on the left so the words sit on calm space.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0, 0.55, 1],
                      colors: [
                        Palette.dark.bg.withValues(alpha: 0.92),
                        Palette.dark.bg.withValues(alpha: 0.6),
                        Palette.dark.bg.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: CodeCap(c.code),
                  ),
                ),
                // The offer on a frosted band that runs edge to edge along
                // the bottom: the photo shows through, softened.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  // Rounded like the card's bottom corners: the blur would
                  // otherwise spill past them as square corners.
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(Sw.rCard),
                    ),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        decoration: BoxDecoration(
                          color: Palette.dark.bg.withValues(alpha: 0.3),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FractionallySizedBox(
                              widthFactor: 0.68,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                c.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: T.heading.copyWith(
                                  fontSize: 18,
                                  height: 1.2,
                                  color: Palette.dark.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Over ${mk(c.minSpend)} · $ends',
                              style: T.meta.fig.tint(Palette.dark.text2),
                            ),
                          ],
                        ),
                      ),
                    ),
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

  @override
  Widget build(BuildContext context) {
    // One dish per kitchen and no photo twice, so the row reads as variety.
    final kitchens = <String>{};
    final photos = <String>{};
    final picks = [
      for (final m in menu)
        if (m.popular &&
            m.available &&
            restaurantById(m.restaurantId).open &&
            kitchens.add(m.restaurantId) &&
            photos.add(foodPhoto(m.kind, m.seed)))
          m,
    ].take(10).toList();
    return DishRow(picks);
  }
}

/// Dishes in a sideways row; tap one to choose options and add it.
class DishRow extends StatelessWidget {
  const DishRow(this.items, {super.key, this.inset = Sw.pad});
  final List<MenuItem> items;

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
        itemBuilder: (_, i) => FadeRise(index: i, child: _Pick(items[i])),
      ),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick(this.m);
  final MenuItem m;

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
                  '${mk(m.price)} · ${restaurantById(m.restaurantId).name}',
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

// ───────────────────────────────────────────────────────────── Grid

/// Restaurants two to a row. Each row takes the height of its taller tile,
/// so larger text sizes never clip.
class RestaurantGrid extends StatelessWidget {
  const RestaurantGrid(
    this.list, {
    super.key,
    this.dishFor = const {},
    this.keyPrefix = '',
    this.inset = Sw.pad,
  });
  final List<Restaurant> list;
  final Map<String, MenuItem> dishFor;
  final String keyPrefix;

  /// Side padding; 0 inside an already padded page.
  final double inset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Column(
        children: [
          for (var i = 0; i < list.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(i)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: i + 1 < list.length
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
    // on the way out (evens' OpenContainer).
    return PressScale(
      child: OpenContainer<void>(
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 420),
        transitionType: ContainerTransitionType.fadeThrough,
        closedColor: Sw.surface1,
        openColor: Sw.bg,
        middleColor: Sw.bg,
        closedElevation: 0,
        openElevation: 0,
        closedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Sw.rCard - 4),
          side: BorderSide(color: Sw.line),
        ),
        openBuilder: (_, _) => RestaurantScreen(restaurant: r, openItem: dish),
        closedBuilder: (context, open) => InkWell(
          onTap: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  PlateArt(
                    kind: r.kind,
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
                  if (!r.open)
                    Positioned(
                      left: 8,
                      bottom: 8,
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            r.name,
                            style: T.label.copyWith(fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (r.verified) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: Sw.accentInk,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.star_rounded, size: 14, color: Sw.star),
                        const SizedBox(width: 2),
                        Text(
                          r.rating.toStringAsFixed(1),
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
