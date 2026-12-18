import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/parallax.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/ui.dart';
import 'cart.dart';
import 'home_feed.dart';

class RestaurantScreen extends StatefulWidget {
  const RestaurantScreen({super.key, required this.restaurant, this.openItem});
  final Restaurant restaurant;

  /// Opens this dish's sheet as soon as the page is shown.
  final MenuItem? openItem;

  @override
  State<RestaurantScreen> createState() => _RestaurantScreenState();
}

class _RestaurantScreenState extends State<RestaurantScreen> {
  final _sc = ScrollController();
  final _keys = <String, GlobalKey>{};
  final _chipsKey = GlobalKey();
  bool _stick = false;
  late final List<MenuItem> _items = itemsFor(widget.restaurant.id);
  late final List<String> _sections = [
    for (final m in _items)
      if (!_seen.contains(m.section) && _seen.add(m.section)) m.section,
  ];
  final _seen = <String>{};
  late String _active = _sections.first;

  double get _barTop =>
      MediaQuery.paddingOf(context).top + heroBarHeight + _chipsHeight;

  @override
  void initState() {
    super.initState();
    for (final s in _sections) {
      _keys[s] = GlobalKey();
    }
    _sc.addListener(_trackSection);
    if (widget.openItem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openItemSheet(context, widget.openItem!);
      });
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  /// Where a keyed sliver starts, in scroll offset; null before layout.
  double? _startOf(GlobalKey key) {
    final o = key.currentContext?.findRenderObject();
    if (o is! RenderSliver || !o.attached) return null;
    return o.constraints.precedingScrollExtent;
  }

  void _trackSection() {
    final offset = _sc.offset;
    var current = _sections.first;
    for (final s in _sections) {
      final start = _startOf(_keys[s]!);
      if (start != null && start - offset <= _barTop + 24) current = s;
    }
    final chips = _startOf(_chipsKey);
    final stick =
        chips != null &&
        chips - offset <= MediaQuery.paddingOf(context).top + heroBarHeight;
    if (current != _active || stick != _stick) {
      setState(() {
        _active = current;
        _stick = stick;
      });
    }
  }

  void _scrollTo(String section) {
    final start = _startOf(_keys[section]!);
    if (start == null) return;
    final target = (start - _barTop).clamp(0.0, _sc.position.maxScrollExtent);
    _sc.animateTo(target, duration: Sw.med, curve: Sw.ease);
  }

  void _trustSheet(Restaurant r) {
    showSwSheet(
      context,
      builder: (_) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Checked by DumaBuy', style: T.heading),
              const SizedBox(height: 16),
              InfoRow('Business registration', 'Verified'),
              InfoRow('Food handling certificate', 'Valid to Aug 2027'),
              if (r.hygiene.isNotEmpty) ...[
                InfoRow('Hygiene inspection', 'Grade ${r.hygiene}'),
                InfoRow('Last checked', r.verifiedOn),
              ],
              const SizedBox(height: 12),
              Text(
                'We check documents before a restaurant goes live and again every year. Food safety reports go straight to our trust team.',
                style: T.small,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    final s = context.store;
    final top = MediaQuery.paddingOf(context).top;
    final fav = s.isFavourite(r.id);
    final showCart = s.cartCount > 0 && s.cartRestaurant?.id == r.id;
    final heroH = 300 + top;

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            controller: _sc,
            slivers: [
              // The photo, with a frosted sheet rising over its lower edge:
              // the photo blurs into the page instead of stopping.
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    ParallaxHero(
                      controller: _sc,
                      height: heroH,
                      fadeBottom: false,
                      child: PlateArt(
                        kind: r.kind,
                        image: r.cover,
                        seed: r.seed,
                        height: heroH,
                      ),
                    ),
                    // The frost under the sheet: a blurred copy of the photo,
                    // moving with the photo's parallax. A live backdrop blur
                    // dropped out after the page scrolled under the bar and
                    // back, leaving the sharp photo showing in the dip.
                    Positioned(
                      top: heroH - _sheetOverlap,
                      left: 0,
                      right: 0,
                      height: _sheetOverlap,
                      child: ClipPath(
                        clipper: const _DipClipper(),
                        child: AnimatedBuilder(
                          animation: _sc,
                          builder: (context, picture) {
                            final o = MediaQuery.disableAnimationsOf(context)
                                ? 0.0
                                : max(0.0, scrollOffsetOf(_sc));
                            return Stack(
                              children: [
                                Positioned(
                                  top: -(heroH - _sheetOverlap) + o * 0.5,
                                  left: 0,
                                  right: 0,
                                  height: heroH,
                                  child: picture!,
                                ),
                              ],
                            );
                          },
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 22,
                              sigmaY: 22,
                              tileMode: TileMode.clamp,
                            ),
                            child: PlateArt(
                              kind: r.kind,
                              image: r.cover,
                              seed: r.seed,
                              height: heroH,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: heroH - _sheetOverlap),
                      child: _FrostSheet(
                        child: _Details(
                          r,
                          popular: [
                            for (final m in _items)
                              if (m.popular && m.available) m,
                          ],
                          onTrust: () => _trustSheet(r),
                        ),
                      ),
                    ),
                    // The logo sits in the dip of the sheet's top edge,
                    // half over the photo.
                    Positioned(
                      top: heroH - _sheetOverlap + _DipClipper._dip - _logo / 2,
                      left: 0,
                      right: 0,
                      child: Center(child: KitchenLogo(r, size: _logo)),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                key: _chipsKey,
                child: _Chips(
                  sections: _sections,
                  active: _active,
                  onTap: _scrollTo,
                ),
              ),
              for (final section in _sections)
                SliverToBoxAdapter(
                  key: _keys[section],
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(section.toUpperCase(), style: T.caps),
                        const SizedBox(height: 6),
                        for (final (i, m)
                            in _items
                                .where((m) => m.section == section)
                                .indexed) ...[
                          if (i > 0) const Hairline(),
                          FadeRise(
                            index: i,
                            child: _ItemRow(m, qty: s.qtyOf(m.id)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: max(160, MediaQuery.sizeOf(context).height * 0.4),
                ),
              ),
            ],
          ),
          if (showCart)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: const ToastClear(child: CartBar()),
            ),
          // Once the chips reach the bar they stay under it.
          if (_stick)
            Positioned(
              left: 0,
              right: 0,
              top: top + heroBarHeight,
              child: _Chips(
                sections: _sections,
                active: _active,
                onTap: _scrollTo,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: HeroBar(
              controller: _sc,
              title: r.name,
              // The name sits on the frosted sheet, just inside its top.
              titleAt: heroH - _sheetOverlap + _nameTop - (top + heroBarHeight),
              leading: KitchenLogo(r, size: 30, ring: 0),
              actions: (onImage) => [
                RoundIcon(
                  Icons.ios_share_rounded,
                  onImage: onImage,
                  tooltip: 'Share',
                  onTap: () => toast(context, 'Link to ${r.name} copied'),
                ),
                const SizedBox(width: 8),
                RoundIcon(
                  fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  onImage: onImage,
                  tooltip: 'Favourite',
                  color: fav ? Sw.accent : (onImage ? Colors.white : null),
                  onTap: () => context.act.toggleFavourite(r.id),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The section chips' strip.
const _chipsHeight = 52.0;

class _Chips extends StatelessWidget {
  const _Chips({
    required this.sections,
    required this.active,
    required this.onTap,
  });
  final List<String> sections;
  final String active;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _chipsHeight,
      color: Sw.bg,
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          itemCount: sections.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => SwChip(
            sections[i],
            selected: sections[i] == active,
            onTap: () => onTap(sections[i]),
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.m, {required this.qty});
  final MenuItem m;
  final int qty;

  @override
  Widget build(BuildContext context) {
    final tags = [
      if (m.popular) 'Popular',
      if (m.vegetarian) 'Vegetarian',
      if (m.spicy) 'Spicy',
    ];
    return InkWell(
      onTap: m.available ? () => openItemSheet(context, m) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.name,
                    style: T.label.tint(m.available ? Sw.text : Sw.text3),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    m.description,
                    style: T.small,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        mk(m.price),
                        style: T.small.medium.tint(Sw.text).fig,
                      ),
                      if (m.wasPrice != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          mk(m.wasPrice!),
                          style: T.meta.fig.copyWith(
                            decoration: TextDecoration.lineThrough,
                            decorationColor: Sw.text3,
                          ),
                        ),
                      ],
                      if (!m.available) ...[
                        const SizedBox(width: 8),
                        Text('Sold out today', style: T.meta.tint(Sw.danger)),
                      ] else if (tags.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            tags.join(' · '),
                            style: T.meta,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Stack(
              clipBehavior: Clip.none,
              children: [
                PlateArt(
                  kind: m.kind,
                  image: m.image,
                  seed: m.seed,
                  width: 96,
                  height: 96,
                  radius: 16,
                  dim: !m.available,
                ),
                if (m.available)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: AnimatedContainer(
                      duration: Sw.fast,
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: qty > 0
                            ? Sw.accent
                            : Sw.bg.withValues(alpha: 0.75),
                        shape: BoxShape.circle,
                      ),
                      child: qty > 0
                          ? Text(
                              '$qty',
                              style: T.small.medium.tint(Sw.onAccent).fig,
                            )
                          : Icon(Icons.add_rounded, size: 18, color: Sw.text),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── Item sheet

Future<void> openItemSheet(BuildContext context, MenuItem item) =>
    showSwSheet(context, builder: (_) => ItemSheet(item: item));

class ItemSheet extends StatefulWidget {
  const ItemSheet({super.key, required this.item});
  final MenuItem item;
  @override
  State<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<ItemSheet> {
  late Option? _size = widget.item.sizes.isEmpty
      ? null
      : widget.item.sizes.first;
  final _extras = <Option>{};
  int _qty = 1;
  final _note = TextEditingController();
  final _sc = ScrollController();

  int get _unit =>
      widget.item.price +
      (_size?.price ?? 0) +
      _extras.fold<int>(0, (a, e) => a + e.price);

  @override
  void dispose() {
    _note.dispose();
    _sc.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final s = context.act;
    final nav = Navigator.of(context);
    final line = CartLine(
      item: widget.item,
      size: _size,
      extras: widget.item.extras.where(_extras.contains).toList(),
      qty: _qty,
      note: _note.text.trim(),
    );
    if (s.addToCart(line) == AddResult.otherRestaurant) {
      final ok = await confirmAction(
        context,
        title: 'Start a new cart?',
        body:
            'Your cart has dishes from ${s.cartRestaurant!.name}. Adding this one clears them.',
        confirmLabel: 'Start new cart',
      );
      if (!ok) return;
      s.addToCart(line, replace: true);
    }
    if (!mounted) return;
    // Shown before the sheet closes, while this context can still reach
    // the app's overlay.
    toast(context, '$_qty× ${widget.item.name} added to your cart');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.item;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              controller: _sc,
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(Sw.pad, 16, Sw.pad, 16),
              children: [
                ParallaxHero(
                  controller: _sc,
                  height: 200,
                  radius: 20,
                  factor: 0.4,
                  fade: false,
                  // Tap to see the dish full screen; it grows out of here.
                  child: Semantics(
                    button: true,
                    label: 'View photo of ${m.name}',
                    child: GestureDetector(
                      onTap: () => showPhotoViewer(
                        context,
                        scope: 'dish-${m.id}',
                        initialIndex: 0,
                        photos: [ViewerPhoto(dishPhoto(m), caption: m.name)],
                      ),
                      child: PhotoThumbHero(
                        scope: 'dish-${m.id}',
                        index: 0,
                        url: dishPhoto(m),
                        radius: 20,
                        child: PlateArt(
                          kind: m.kind,
                          image: m.image,
                          seed: m.seed,
                          height: 200,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(m.name, style: T.title),
                const SizedBox(height: 6),
                Text(m.description, style: T.body),
                if (m.allergens.isNotEmpty || m.vegetarian || m.spicy) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: Sw.text3,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          [
                            if (m.allergens.isNotEmpty)
                              'Contains ${m.allergens.join(', ')}',
                            if (m.vegetarian) 'Vegetarian',
                            if (m.spicy) 'Spicy',
                          ].join(' · '),
                          style: T.meta,
                        ),
                      ),
                    ],
                  ),
                ],
                if (m.sizes.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Text('Size', style: T.heading)),
                      Text('Choose 1', style: T.meta),
                    ],
                  ),
                  for (final o in m.sizes)
                    OptionRow(
                      title: o.name,
                      trailing: o.price > 0 ? '+${mk(o.price)}' : null,
                      selected: _size == o,
                      onTap: () => setState(() => _size = o),
                    ),
                ],
                if (m.extras.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: Text('Extras', style: T.heading)),
                      Text('Optional', style: T.meta),
                    ],
                  ),
                  for (final o in m.extras)
                    OptionRow(
                      title: o.name,
                      trailing: o.price > 0 ? '+${mk(o.price)}' : null,
                      selected: _extras.contains(o),
                      square: true,
                      onTap: () => setState(
                        () => _extras.contains(o)
                            ? _extras.remove(o)
                            : _extras.add(o),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                Text('Note for the kitchen', style: T.heading),
                const SizedBox(height: 10),
                SwField(
                  controller: _note,
                  hint: 'For example, no onions',
                  maxLines: 2,
                ),
              ],
            ),
          ),
          Container(height: 1, color: Sw.line),
          Padding(
            padding: EdgeInsets.fromLTRB(
              Sw.pad,
              12,
              Sw.pad,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Row(
              children: [
                QtyStepper(
                  value: _qty,
                  onChanged: (v) => setState(() => _qty = v),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SwButton('Add · ${mk(_unit * _qty)}', onPressed: _add),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── Header

/// How far the frosted sheet rises over the bottom of the photo.
const _sheetOverlap = 72.0;

/// The logo's size, and where the name starts below the sheet's top: far
/// enough down to clear the half of the logo that sits on the sheet.
const _logo = 76.0;
const _nameTop = _DipClipper._dip + _logo / 2 + 12;

/// The page's top sheet: frosted glass where it lies over the photo,
/// turning solid page colour below.
class _FrostSheet extends StatelessWidget {
  const _FrostSheet({required this.child});
  final Widget child;

  /// The frosted band: exactly the part over the photo. The wash reaches
  /// the page colour where the photo ends, so its grey fades out there
  /// instead of stopping at a hard line.
  static const _band = _sheetOverlap;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const _DipClipper(),
      child: Stack(
        children: [
          // A milky wash over the blurred photo copy beneath, fading to
          // the page colour.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _band,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.55, 1],
                  colors: [
                    Sw.bg.withValues(alpha: 0.45),
                    Sw.bg.withValues(alpha: 0.8),
                    Sw.bg,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: _band,
            bottom: 0,
            child: ColoredBox(color: Sw.bg),
          ),
          child,
        ],
      ),
    );
  }
}

/// The sheet's outline: rounded shoulders, and a shallow dip in the middle
/// of its top edge that the dish on the photo sits down into.
class _DipClipper extends CustomClipper<Path> {
  const _DipClipper();

  static const _r = Sw.rSheet;
  static const _dip = 14.0;

  @override
  Path getClip(Size s) {
    final w = s.width;
    return Path()
      ..moveTo(0, s.height)
      ..lineTo(0, _r)
      ..quadraticBezierTo(0, 0, _r, 0)
      ..cubicTo(w * 0.3, 0, w * 0.33, _dip, w * 0.5, _dip)
      ..cubicTo(w * 0.67, _dip, w * 0.7, 0, w - _r, 0)
      ..quadraticBezierTo(w, 0, w, _r)
      ..lineTo(w, s.height)
      ..close();
  }

  @override
  bool shouldReclip(_DipClipper oldClipper) => false;
}

/// Name and rating, the delivery facts, the hygiene check, what the kitchen
/// is about, and its popular dishes.
class _Details extends StatelessWidget {
  const _Details(this.r, {required this.popular, required this.onTrust});
  final Restaurant r;
  final List<MenuItem> popular;
  final VoidCallback onTrust;

  @override
  Widget build(BuildContext context) {
    final free = r.deliveryFee == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sw.pad, _nameTop, Sw.pad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name and rating, centred under the logo.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  r.name,
                  textAlign: TextAlign.center,
                  style: r.nameFont == null
                      ? T.title.copyWith(fontSize: 24)
                      : T.title.copyWith(
                          fontFamily: r.nameFont,
                          fontSize: 34,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0,
                          height: 1.1,
                        ),
                ),
              ),
              if (showVerifiedBadge && r.verified) ...[
                const SizedBox(width: 6),
                Icon(Icons.verified_rounded, size: 18, color: Sw.accentInk),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.star_rounded, size: 16, color: Sw.star),
              const SizedBox(width: 3),
              Text(
                r.ratingLabel,
                style: T.small.fig.copyWith(
                  color: Sw.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Flexible(
                child: Text(
                  ' (${r.reviewCount})  ·  ${r.cuisine}  ·  ${r.area}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.small.fig.tint(Sw.text3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // The delivery facts, split by thin rules.
          IntrinsicHeight(
            child: Row(
              children: [
                _fact(
                  Icons.delivery_dining_outlined,
                  free ? 'Free delivery' : mk(r.deliveryFee),
                  free ? Sw.success : null,
                ),
                VerticalDivider(color: Sw.lineStrong, width: 1),
                _fact(Icons.schedule_rounded, r.eta, null),
                VerticalDivider(color: Sw.lineStrong, width: 1),
                _fact(Icons.near_me_outlined, '${r.distanceKm} km', null),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // The hygiene check, in a pill like the reference's rider row.
          Material(
            color: Sw.surface1,
            shape: StadiumBorder(side: BorderSide(color: Sw.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTrust,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Sw.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        size: 20,
                        color: Sw.accentInk,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.hygiene.isEmpty
                                ? 'Verified restaurant'
                                : 'Hygiene grade ${r.hygiene}',
                            style: T.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Checked by DumaBuy',
                            style: T.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Sw.surface2,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 22,
                        color: Sw.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.storefront_outlined, size: 16, color: Sw.text3),
              const SizedBox(width: 6),
              Text(
                r.open
                    ? 'Open · closes ${r.closes}'
                    : 'Closed · opens ${r.opens}',
                style: T.small.fig.tint(r.open ? Sw.text2 : Sw.danger),
              ),
              const Spacer(),
              Text('Minimum ${mk(r.minOrder)}', style: T.small.fig),
            ],
          ),
          if (!r.open) ...[
            const SizedBox(height: 14),
            SwCard(
              color: Sw.surface2,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: Sw.text2),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Closed now. You can still order and schedule it for after ${r.opens}.',
                      style: T.small.tint(Sw.text),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          Text('About', style: T.heading.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          Text(r.about, style: T.small.copyWith(height: 1.55)),
          if (popular.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('Popular here', style: T.heading.copyWith(fontSize: 17)),
            const SizedBox(height: 12),
            DishRow(popular, inset: 0, showKitchen: false),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String text, Color? tint) => Expanded(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 17, color: tint ?? Sw.text2),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.small.fig.copyWith(
              color: tint ?? Sw.text,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A kitchen's logo in a white ring; its initials on orange until it has one.
class KitchenLogo extends StatelessWidget {
  const KitchenLogo(this.r, {super.key, required this.size, this.ring = 4});
  final Restaurant r;
  final double size;
  final double ring;

  @override
  Widget build(BuildContext context) {
    final inner = size - ring * 2;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: ring == 0
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: ClipOval(
        child: r.logo != null
            ? Container(
                color: r.logoBg ?? Colors.white,
                // Brand marks are rarely round: show the whole mark inside
                // the ring instead of cropping it.
                padding: EdgeInsets.all(inner * 0.08),
                child: Image(
                  image: photoFrom(r.logo!),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => _initials(inner),
                ),
              )
            : _initials(inner),
      ),
    );
  }

  Widget _initials(double d) => ColoredBox(
    color: Sw.accent,
    child: Center(
      child: Text(
        r.initials,
        style: T.heading.copyWith(
          fontSize: d * 0.36,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: Sw.onAccent,
        ),
      ),
    ),
  );
}
