import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/catalog.dart';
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
import 'entry.dart';
import 'home_feed.dart';
import 'schedule.dart';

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
  late List<MenuItem> _items = itemsFor(widget.restaurant.id);
  late List<String> _sections = _sectionsOf(_items);
  late String _active = _sections.first;

  /// The time [_items] are for. Null is now.
  DateTime? _menuFor;

  static List<String> _sectionsOf(List<MenuItem> items) => [
    ...{for (final m in items) m.section},
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final when = context.store.whenFor(widget.restaurant);
    if (when != _menuFor) _readMenu(when);
  }

  /// Shows what the kitchen makes at the chosen time, which may differ from
  /// what it makes now.
  Future<void> _readMenu(DateTime? when) async {
    _menuFor = when;
    try {
      final items = await fetchMenu(widget.restaurant, when);
      if (!mounted || _menuFor != when || items.isEmpty) return;
      setState(() {
        _items = items;
        _sections = _sectionsOf(items);
        for (final s in _sections) {
          _keys.putIfAbsent(s, GlobalKey.new);
        }
        if (!_sections.contains(_active)) _active = _sections.first;
      });
    } catch (e) {
      // The menu on screen stays; the cart says so if a dish isn't made then.
      debugPrint('Menu not read: $e');
    }
  }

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
                  onTap: () => tapFavourite(context, r.id),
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
    final tags = [if (m.vegetarian) 'Vegetarian', if (m.spicy) 'Spicy'];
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

/// The dish with its choices, to add it, or to change a [line] in the cart.
Future<void> openItemSheet(
  BuildContext context,
  MenuItem item, {
  CartLine? line,
}) => showSwSheet(
  context,
  builder: (_) => ItemSheet(item: item, line: line),
);

class ItemSheet extends StatefulWidget {
  const ItemSheet({super.key, required this.item, this.line});
  final MenuItem item;

  /// The line being changed. Null when adding.
  final CartLine? line;
  @override
  State<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<ItemSheet> {
  late Option? _size =
      widget.line?.size ??
      widget.item.defaultSize ??
      widget.item.sizes.firstOrNull;
  late final _extras = <Option>{...?widget.line?.extras};
  late int _qty = widget.line?.qty ?? 1;
  late final _note = TextEditingController(text: widget.line?.note);
  bool _saving = false;

  int _chosen(OptionGroup g) => g.options.where(_extras.contains).length;

  /// The first group that still needs a choice.
  OptionGroup? get _missing =>
      widget.item.choices.where((g) => _chosen(g) < g.min).firstOrNull;

  /// Picks or drops [o]. Where only one may be picked, it takes the place of
  /// the other.
  void _toggle(OptionGroup g, Option o) => setState(() {
    if (_extras.contains(o)) {
      if (g.max > 1 || g.min == 0) _extras.remove(o);
      return;
    }
    if (g.max == 1) _extras.removeAll(g.options);
    if (_chosen(g) < g.max) _extras.add(o);
  });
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
      extras: [
        for (final g in widget.item.choices)
          for (final o in g.options)
            if (_extras.contains(o)) o,
      ],
      qty: _qty,
      note: _note.text.trim(),
    );
    final editing = widget.line;
    if (editing != null) {
      // The cart page says so if this can't be saved.
      s.changeLine(editing, line);
      nav.pop();
      return;
    }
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
    setState(() => _saving = true);
    final problem = await s.cartSaved;
    if (!mounted) return;
    if (problem != null) {
      setState(() => _saving = false);
      toast(context, problem);
      return;
    }
    // Shown before the sheet closes, while this context can still reach
    // the app's overlay.
    toast(context, '$_qty× ${widget.item.name} added to your cart');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.item;
    final r = restaurantById(m.restaurantId);
    final missing = _missing;
    final shut = !r.open && context.store.whenFor(r) == null;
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
                for (final g in m.choices) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: Text(g.name, style: T.heading)),
                      const SizedBox(width: 12),
                      Text(g.rule, style: T.meta),
                    ],
                  ),
                  for (final o in g.options)
                    OptionRow(
                      title: o.name,
                      trailing: o.price > 0 ? '+${mk(o.price)}' : null,
                      selected: _extras.contains(o),
                      square: g.max > 1 || g.min == 0,
                      // At the most, one must be dropped to pick another.
                      enabled:
                          g.max == 1 ||
                          _extras.contains(o) ||
                          _chosen(g) < g.max,
                      onTap: () => _toggle(g, o),
                    ),
                ],
                const SizedBox(height: 20),
                Text('Note for the kitchen', style: T.heading),
                const SizedBox(height: 10),
                SwField(
                  controller: _note,
                  hint: 'For example, no onions',
                  maxLines: 2,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(CartLine.maxNote),
                  ],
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
                  child: SwButton(
                    shut
                        ? r.takesLater
                              ? 'Pick a time'
                              : 'Opens ${r.opens}'
                        : missing != null
                        ? 'Choose ${missing.name}'
                        : '${widget.line == null ? 'Add' : 'Update'} · ${mk(_unit * _qty)}',
                    loading: _saving,
                    onPressed: shut
                        ? r.takesLater
                              ? () => pickTime(context, r)
                              : null
                        : missing != null
                        ? null
                        : _add,
                  ),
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

/// Name, the delivery facts, what the kitchen is about, and a few dishes.
class _Details extends StatelessWidget {
  const _Details(this.r, {required this.popular});
  final Restaurant r;
  final List<MenuItem> popular;

  @override
  Widget build(BuildContext context) {
    final free = r.freeDelivery;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sw.pad, _nameTop, Sw.pad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name and cuisine, centred under the logo.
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
            ],
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '${r.cuisine}  ·  ${r.area}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.small.fig.tint(Sw.text3),
            ),
          ),
          const SizedBox(height: 18),
          // The delivery facts, split by thin rules.
          IntrinsicHeight(
            child: Row(
              children: [
                _fact(
                  Icons.delivery_dining_outlined,
                  r.delivers && !free ? mk(r.deliveryFee) : r.feeText,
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
          // Side by side, or one under the other when the text is large.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: [
                Semantics(
                  button: r.branchPath != null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: r.branchPath == null
                        ? null
                        : () => showSwSheet<void>(
                            context,
                            builder: (_) => _HoursSheet(r),
                          ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 16,
                          color: Sw.text3,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            r.open
                                ? 'Open · closes ${r.closes}'
                                : 'Closed · opens ${r.opens}',
                            style: T.small.fig.tint(
                              r.open ? Sw.text2 : Sw.danger,
                            ),
                          ),
                        ),
                        if (r.branchPath != null)
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: Sw.text3,
                          ),
                      ],
                    ),
                  ),
                ),
                if (r.minOrder > 0)
                  Text('Minimum ${mk(r.minOrder)}', style: T.small.fig),
              ],
            ),
          ),
          if (r.takesLater || !r.open) ...[
            const SizedBox(height: 14),
            _When(r),
          ],
          const SizedBox(height: 22),
          Text('About', style: T.heading.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          Text(r.about, style: T.small.copyWith(height: 1.55)),
          if (popular.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('Quick picks', style: T.heading.copyWith(fontSize: 17)),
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

/// When food from here would be for, and a way to change that where the
/// restaurant takes orders ahead.
class _When extends StatelessWidget {
  const _When(this.r);
  final Restaurant r;

  @override
  Widget build(BuildContext context) {
    final when = context.store.whenFor(r);
    return SwCard(
      color: Sw.surface2,
      onTap: r.takesLater ? () => pickTime(context, r) : null,
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 18, color: Sw.text2),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              when != null
                  ? 'For ${timeLabel(when)}'
                  : r.open
                  ? 'As soon as possible'
                  : r.takesLater
                  ? 'Closed now. Order for later'
                  : 'Closed now. Have a look at the menu, and order from ${r.opens}.',
              style: T.small.tint(Sw.text),
            ),
          ),
          if (r.takesLater) ...[
            const SizedBox(width: 12),
            Text(
              when == null ? 'Pick a time' : 'Change',
              style: T.small.medium.tint(Sw.accentInk),
            ),
          ],
        ],
      ),
    );
  }
}

/// When a branch is open through the week, and the dates that differ.
class _HoursSheet extends StatefulWidget {
  const _HoursSheet(this.r);
  final Restaurant r;
  @override
  State<_HoursSheet> createState() => _HoursSheetState();
}

class _HoursSheetState extends State<_HoursSheet> {
  late Future<OpeningHours> _hours = fetchHours(widget.r.branchPath!);

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  String _text(List<String> periods) =>
      periods.isEmpty ? 'Closed' : periods.join(', ');

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _hours,
    builder: (context, snap) {
      final h = snap.data;
      final today = DateTime.now().weekday;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        children: [
          Text('Opening hours', style: T.heading),
          const SizedBox(height: 4),
          Text('${widget.r.name} · ${widget.r.area}', style: T.meta),
          const SizedBox(height: 12),
          if (snap.hasError) ...[
            Text(apiErrorText(snap.error!), style: T.small),
            const SizedBox(height: 16),
            SwButton(
              'Try again',
              kind: BtnKind.secondary,
              onPressed: () => setState(() {
                _hours = fetchHours(widget.r.branchPath!);
              }),
            ),
          ] else if (h == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            for (final (i, periods) in h.week.indexed)
              InfoRow(_days[i], _text(periods), strong: i + 1 == today),
            if (h.dates.isNotEmpty) ...[
              const Hairline(vertical: 10),
              Text('Different on', style: T.label),
              for (final (date, periods) in h.dates)
                InfoRow('${weekday(date)} ${dayMonth(date)}', _text(periods)),
            ],
          ],
        ],
      );
    },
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
