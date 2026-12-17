import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../data/locate.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/count_badge.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui.dart';
import 'addresses.dart';
import 'cart.dart';
import 'home_feed.dart';
import 'inbox.dart';
import 'order_screen.dart';
import 'restaurant.dart';
import 'shell.dart';

enum _Sort { nearest, rating, fastest }

/// What the filters sheet decides.
class _Filters {
  const _Filters({
    this.sort = _Sort.nearest,
    this.openNow = false,
    this.freeDelivery = false,
    this.topRated = false,
  });
  final _Sort sort;
  final bool openNow;
  final bool freeDelivery;

  /// Only places rated 4.5 or more; set from the quick chips.
  final bool topRated;
  int get count =>
      (sort != _Sort.nearest ? 1 : 0) +
      (openNow ? 1 : 0) +
      (freeDelivery ? 1 : 0) +
      (topRated ? 1 : 0);
  _Filters copy({
    _Sort? sort,
    bool? openNow,
    bool? freeDelivery,
    bool? topRated,
  }) => _Filters(
    sort: sort ?? this.sort,
    openNow: openNow ?? this.openNow,
    freeDelivery: freeDelivery ?? this.freeDelivery,
    topRated: topRated ?? this.topRated,
  );
}

/// Home, laid out like evens' Discover: a header that frosts once you scroll,
/// a hero line, an inline search pill with filters, categories, then every
/// restaurant. Tap one to see what it offers.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _category;
  String _query = '';
  _Filters _filters = const _Filters();
  bool _scrolled = false;
  final _search = TextEditingController();

  /// True while the feed loads, on opening and on pull to refresh.
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the feed, showing skeletons meanwhile. With no server yet this
  /// re-reads the phone's location (when delivering there) and gives the
  /// pictures a moment to decode; a real fetch goes here.
  Future<void> _load() async {
    setState(() => _loading = true);
    final s = context.act;
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 700)),
      if (s.address?.id == 'current')
        addressHere()
            .then((here) {
              if (here != null && mounted) s.saveAddress(here);
            })
            .catchError((_) {}),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  /// Restaurants that match the category, the filters and the query. A query
  /// matches the name, the cuisine or any dish on the menu; [dishFor] keeps
  /// the matching dish so the card can say why it's there.
  List<Restaurant> _results(_Filters f, [Map<String, MenuItem>? dishFor]) {
    final q = _query.trim().toLowerCase();
    final list = restaurants.where((r) {
      if (_category != null && !r.categoryIds.contains(_category)) return false;
      if (f.openNow && !r.open) return false;
      if (f.freeDelivery && r.deliveryFee != 0) return false;
      if (f.topRated && r.rating < 4.5) return false;
      if (q.isEmpty) return true;
      if (r.name.toLowerCase().contains(q) ||
          r.cuisine.toLowerCase().contains(q)) {
        return true;
      }
      final dish = menu.where(
        (m) => m.restaurantId == r.id && m.name.toLowerCase().contains(q),
      );
      if (dish.isEmpty) return false;
      dishFor?[r.id] = dish.first;
      return true;
    }).toList();
    list.sort((x, y) {
      if (x.open != y.open) return x.open ? -1 : 1;
      // Known brands, the ones with a logo, lead the default order.
      final bx = x.logo != null, by = y.logo != null;
      if (f.sort == _Sort.nearest && bx != by) return bx ? -1 : 1;
      return switch (f.sort) {
        _Sort.nearest => x.distanceKm.compareTo(y.distanceKm),
        _Sort.rating => y.rating.compareTo(x.rating),
        _Sort.fastest => x.etaMin.compareTo(y.etaMin),
      };
    });
    return list;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  Future<void> _openFilters() async {
    _unfocus();
    final f = await showModalBottomSheet<_Filters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) =>
          _FiltersSheet(initial: _filters, countFor: (f) => _results(f).length),
    );
    if (f != null) setState(() => _filters = f);
  }

  Future<void> _allCategories() async {
    _unfocus();
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _CategoriesSheet(active: _category),
    );
    if (id != null) setState(() => _category = id.isEmpty ? null : id);
  }

  void _clearAll() => setState(() {
    _search.clear();
    _query = '';
    _filters = const _Filters();
  });

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final a = s.address;
    final top = MediaQuery.paddingOf(context).top;
    final dishFor = <String, MenuItem>{};
    final list = _results(_filters, dishFor);
    final searching = _query.trim().isNotEmpty;
    final first = s.signedIn ? s.name.split(' ').first : 'there';
    final filtered = _filters.count > 0;
    final browsing = !searching && !filtered && _category == null;

    return Stack(
      children: [
        // Metrics notifications too: when a filter shortens the list, the
        // offset snaps back to 0 without a scroll event.
        NotificationListener<Notification>(
          onNotification: (n) {
            final m = switch (n) {
              ScrollNotification(:final metrics, :final depth)
                  when depth == 0 =>
                metrics,
              ScrollMetricsNotification(:final metrics, :final depth)
                  when depth == 0 =>
                metrics,
              _ => null,
            };
            if (m == null || m.axis != Axis.vertical) return false;
            final on = m.pixels > 4;
            if (on != _scrolled) setState(() => _scrolled = on);
            if (n is ScrollStartNotification && n.dragDetails != null) {
              _unfocus();
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: _load,
            // Below the floating top bar, not hidden under it.
            edgeOffset: top + 66,
            color: Sw.accent,
            backgroundColor: Sw.surface1,
            child: ListView(
              // Pull to refresh works even when the list is short.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(
                top: top + 66,
                bottom: shellBottomInset(context),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sw.pad, 10, Sw.pad, 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${_greeting()}, '),
                        TextSpan(
                          text: first,
                          style: TextStyle(
                            color: Sw.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body.copyWith(color: Sw.text2),
                  ),
                ),
                // Bold, light, bold, with a little accent spark on the end.
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sw.pad, 2, Sw.pad, 0),
                  // One line on any width: it shrinks before it wraps.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'What\u2019s '),
                          TextSpan(
                            text: 'Your Craving ',
                            style: TextStyle(
                              color: Sw.text3,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const TextSpan(text: 'Today?'),
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.top,
                            child: _Spark(size: 14),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      style: T.display.copyWith(
                        fontSize: 30,
                        letterSpacing: -1.1,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                // Search pill, with the filters button inside it.
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Sw.surface1,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Sw.line),
                    ),
                    padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 18, color: Sw.text3),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _search,
                            onChanged: (v) => setState(() => _query = v),
                            textInputAction: TextInputAction.search,
                            style: T.body.copyWith(
                              color: Sw.text,
                              fontSize: 14.5,
                            ),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: 'Nsima, chambo, pizza…',
                              hintStyle: T.body.copyWith(
                                color: Sw.text3,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                        if (_query.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() {
                              _search.clear();
                              _query = '';
                            }),
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Sw.text3,
                              ),
                            ),
                          ),
                        Semantics(
                          button: true,
                          label: 'Filters',
                          child: PressScale(
                            scale: 0.9,
                            child: GestureDetector(
                              onTap: _openFilters,
                              child: AnimatedContainer(
                                duration: Sw.fast,
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: filtered ? Sw.accent : Sw.surface2,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: filtered
                                        ? Colors.transparent
                                        : Sw.line,
                                  ),
                                ),
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 18,
                                  color: filtered ? Sw.onAccent : Sw.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (filtered) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad + 4),
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 12, color: Sw.accentInk),
                        const SizedBox(width: 4),
                        Text(
                          '${_filters.count} ${_filters.count == 1 ? 'filter' : 'filters'} on',
                          style: T.meta.copyWith(
                            color: Sw.accentInk,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _filters = const _Filters()),
                          child: Text('· Clear', style: T.meta),
                        ),
                      ],
                    ),
                  ),
                ],
                for (final o in s.activeOrders.take(2)) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: ActiveOrderCard(o),
                  ),
                ],
                if (_loading)
                  const HomeFeedSkeleton()
                else ...[
                  if (!searching) ...[
                    // The carousel already leaves room above the cards for
                    // the food that rises out of them.
                    const SizedBox(height: 4),
                    const PromoCarousel(),
                  ],
                  _SectionHead('Category', top: 24, onSeeAll: _allCategories),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Row(
                      spacing: 8,
                      children: [
                        _CategoryPill(
                          'All',
                          selected: _category == null,
                          onTap: () => setState(() => _category = null),
                        ),
                        for (final c in categories)
                          _CategoryPill(
                            c.name,
                            photo: foodPhoto(c.kind, 0),
                            selected: _category == c.id,
                            onTap: () => setState(() => _category = c.id),
                          ),
                      ],
                    ),
                  ),
                  if (browsing) ...[
                    const _SectionHead('Big brands near you', top: 24),
                    const BrandRow(),
                    const _SectionHead('Popular right now', top: 20),
                    const SizedBox(height: 8),
                    const QuickPicks(),
                  ],
                  _SectionHead(
                    searching
                        ? 'Results'
                        : _category == null
                        ? 'All restaurants'
                        : categoryById(_category!).name,
                    count: list.length,
                    top: 24,
                  ),
                  const SizedBox(height: 6),
                  _QuickFilters(
                    filters: _filters,
                    onSort: _openFilters,
                    onChanged: (f) => setState(() => _filters = f),
                  ),
                  const SizedBox(height: 14),
                  if (list.isEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: searching
                          ? 'Nothing matches "${_query.trim()}"'
                          : 'No restaurants here yet',
                      body: searching
                          ? 'Try a dish, a restaurant or a cuisine'
                          : 'Try another category or clear the filters',
                      action: searching || filtered
                          ? SwButton(
                              searching ? 'Clear search' : 'Clear filters',
                              icon: Icons.close_rounded,
                              kind: BtnKind.secondary,
                              compact: true,
                              expand: false,
                              onPressed: _clearAll,
                            )
                          : null,
                    ),
                  RestaurantGrid(
                    list,
                    dishFor: dishFor,
                    keyPrefix: '${_category}_${_filters.sort}_',
                  ),
                ],
              ],
            ),
          ),
        ),
        // Frosted header: clear at rest, a surface once content passes under.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          // Rounded at the bottom, like the nav pill, once it turns solid.
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(Sw.rBar),
            ),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: _scrolled ? 18 : 0,
                sigmaY: _scrolled ? 18 : 0,
              ),
              child: AnimatedContainer(
                duration: Sw.fast,
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  color: Sw.bg.withValues(alpha: _scrolled ? 0.6 : 0),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(Sw.rBar),
                  ),
                  border: Border.all(
                    color: _scrolled ? Sw.line : Colors.transparent,
                    width: 0.6,
                  ),
                ),
                padding: EdgeInsets.fromLTRB(Sw.pad, top + 10, Sw.pad, 10),
                // A scooter coin and where it delivers on the left; the
                // bell and the cart, each with its count, on the right.
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: a == null
                            ? 'Add a delivery address'
                            : 'Delivering to ${a.full}. Change',
                        excludeSemantics: true,
                        child: PressScale(
                          scale: 0.97,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _unfocus();
                              showAddressPicker(context);
                            },
                            child: Row(
                              children: [
                                const _RoundIcon(
                                  icon: Icons.delivery_dining_rounded,
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Deliver to', style: T.meta),
                                      const SizedBox(height: 1),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              a == null
                                                  ? 'Add an address'
                                                  : a.full,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: T.label.copyWith(
                                                fontSize: 14.5,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 18,
                                            color: Sw.text2,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _RoundIcon(
                      icon: Icons.notifications_none_rounded,
                      count: s.unread,
                      label: s.unread > 0
                          ? 'Notifications, ${s.unread} unread'
                          : 'Notifications',
                      onTap: () {
                        _unfocus();
                        go(context, const NotificationsScreen());
                      },
                    ),
                    const SizedBox(width: 8),
                    _RoundIcon(
                      icon: Icons.shopping_basket_outlined,
                      count: s.cartCount,
                      label: s.cartCount > 0
                          ? 'Cart, ${s.cartCount} items'
                          : 'Cart',
                      onTap: () {
                        _unfocus();
                        go(context, const CartScreen());
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A round button on a raised surface, like the top bar's in the reference:
/// an icon, and its count on a coin at the top right. Without [onTap] it is
/// only a picture, for a row that is tappable as a whole.
class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.icon,
    this.count = 0,
    this.label,
    this.onTap,
  });
  final IconData icon;
  final int count;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final coin = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Sw.surface1,
            shape: BoxShape.circle,
            border: Border.all(color: Sw.line),
          ),
          child: Icon(icon, size: 21, color: Sw.text),
        ),
        Positioned(top: -3, right: -3, child: CountBadge(count, ring: Sw.bg)),
      ],
    );
    if (onTap == null) return coin;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: PressScale(
        scale: 0.9,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: coin,
        ),
      ),
    );
  }
}

/// Three short accent strokes fanning up and right, the spark on the end of
/// the home headline.
class _Spark extends StatelessWidget {
  const _Spark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2),
    child: CustomPaint(size: Size.square(size), painter: _SparkPainter()),
  );
}

class _SparkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Sw.accent
      ..strokeWidth = size.width * 0.13
      ..strokeCap = StrokeCap.round;
    final o = Offset(0, size.height);
    for (final (deg, len) in [(-80.0, 0.62), (-45.0, 0.78), (-10.0, 0.62)]) {
      final r = deg * math.pi / 180;
      final dir = Offset(math.cos(r), math.sin(r));
      canvas.drawLine(
        o + dir * size.width * 0.3,
        o + dir * size.width * (0.3 + len),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => false;
}

/// The evens filters sheet: Reset · Filters header, uppercase sections, and
/// a "Show N restaurants" button that counts live.
class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({required this.initial, required this.countFor});
  final _Filters initial;
  final int Function(_Filters) countFor;
  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late _Filters f = widget.initial;

  Widget _section(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: T.caps.copyWith(fontSize: 11.5)),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _toggle(
    IconData icon,
    String title,
    String sub,
    bool v,
    ValueChanged<bool> on,
  ) => GestureDetector(
    onTap: () => on(!v),
    behavior: HitTestBehavior.opaque,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Sw.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: Sw.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: T.label.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(sub, style: T.meta.copyWith(fontSize: 11.5)),
              ],
            ),
          ),
          Switch(value: v, onChanged: on),
        ],
      ),
    ),
  );

  Widget _sortChip(_Sort v, String label) {
    final on = f.sort == v;
    return GestureDetector(
      onTap: () => setState(() => f = f.copy(sort: v)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Sw.text : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: on ? Colors.transparent : Sw.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (on) ...[
              Icon(Icons.check_rounded, size: 12, color: Sw.bg),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: T.small.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: on ? Sw.bg : Sw.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.countFor(f);
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Sw.surface1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 60,
              offset: const Offset(0, -20),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Sw.text4,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Sw.line)),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => f = const _Filters()),
                    child: Text(
                      'Reset',
                      style: T.small.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Filters',
                    style: T.label.copyWith(
                      fontSize: 15.5,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 36),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _section(
                    'Sort by',
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        _sortChip(_Sort.nearest, 'Nearest'),
                        _sortChip(_Sort.rating, 'Top rated'),
                        _sortChip(_Sort.fastest, 'Fastest'),
                      ],
                    ),
                  ),
                  _section(
                    'Show',
                    Column(
                      children: [
                        _toggle(
                          Icons.schedule_rounded,
                          'Open now',
                          'Hide kitchens that are closed',
                          f.openNow,
                          (v) => setState(() => f = f.copy(openNow: v)),
                        ),
                        const SizedBox(height: 8),
                        _toggle(
                          Icons.delivery_dining_outlined,
                          'Free delivery',
                          'Only places that deliver for free',
                          f.freeDelivery,
                          (v) => setState(() => f = f.copy(freeDelivery: v)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SwButton(
                    n == 0
                        ? 'No restaurants match'
                        : 'Show $n ${n == 1 ? 'restaurant' : 'restaurants'}',
                    icon: Icons.arrow_forward_rounded,
                    iconAfter: true,
                    onPressed: n == 0 ? null : () => Navigator.pop(context, f),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every category in a grid, as evens' categories sheet. Pops the picked id;
/// an empty id means All.
class _CategoriesSheet extends StatelessWidget {
  const _CategoriesSheet({required this.active});
  final String? active;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final items = [
      (id: '', name: 'All', icon: Icons.restaurant_rounded),
      for (final c in categories) (id: c.id, name: c.name, icon: c.icon),
    ];
    return Container(
      constraints: BoxConstraints(
        maxHeight: mq.size.height - mq.padding.top - 24,
      ),
      decoration: BoxDecoration(
        color: Sw.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + mq.padding.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Sw.surface3,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('Browse by category', style: T.heading.copyWith(fontSize: 18)),
            const SizedBox(height: 4),
            Text(
              'Tap one to filter restaurants',
              style: T.small.tint(Sw.text3),
            ),
            const SizedBox(height: 20),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.15,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final c = items[i];
                final on = (active ?? '') == c.id;
                return PressScale(
                  scale: 0.95,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context, c.id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: on ? Sw.accent : Sw.surface2,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: on ? Colors.transparent : Sw.line,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            c.icon,
                            size: 26,
                            color: on ? Sw.onAccent : Sw.text2,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            c.name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: T.meta.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: on ? Sw.onAccent : Sw.text2,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: Sw.surface2,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Sw.line),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: Sw.text2,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Show less',
                      style: T.small.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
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

class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    return ShineCard(
      onTap: () => go(context, OrderScreen(orderId: o.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(o.restaurant.name, style: T.small)),
              Text(
                o.isDelivery ? 'Arrives ${clock(o.etaAt)}' : 'Pickup',
                style: T.small.fig,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(o.headline, style: T.heading),
          const SizedBox(height: 14),
          RouteMark(progress: o.progress, width: double.infinity, thickness: 3),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(o.id, style: T.meta.fig),
              const Spacer(),
              Text('Track order', style: T.small.tint(Sw.text)),
              Icon(Icons.chevron_right_rounded, size: 18, color: Sw.text3),
            ],
          ),
        ],
      ),
    );
  }
}

/// One restaurant: its photo, name, rating and what delivery costs.
/// The whole card opens the restaurant's menu.
class RestaurantCard extends StatelessWidget {
  const RestaurantCard(this.r, {super.key, this.compact = false, this.dish});
  final Restaurant r;
  final bool compact;

  /// When a search matched a dish, the card names it and opens on it.
  final MenuItem? dish;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final fav = s.isFavourite(r.id);
    final fee = r.deliveryFee == 0
        ? 'Free delivery'
        : '${mk(r.deliveryFee)} delivery';
    return PressScale(
      child: Material(
        color: Sw.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Sw.rCard),
          side: BorderSide(color: Sw.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              go(context, RestaurantScreen(restaurant: r, openItem: dish)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  PlateArt(
                    kind: r.kind,
                    seed: r.seed,
                    height: compact ? 120 : 172,
                    dim: !r.open,
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: RoundIcon(
                      fav
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 36,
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
                      left: 12,
                      bottom: 12,
                      child: _ImageTag('Closed · opens ${r.opens}'),
                    )
                  else ...[
                    if (r.isNew)
                      const Positioned(
                        left: 12,
                        top: 12,
                        child: _ImageTag('New'),
                      ),
                    Positioned(left: 12, bottom: 12, child: _ImageTag(r.eta)),
                  ],
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A brand's logo beside its name, so it is known
                    // before the name is read.
                    Row(
                      children: [
                        if (r.logo != null) ...[
                          KitchenLogo(r, size: compact ? 38 : 46, ring: 2),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            r.name,
                                            style: compact
                                                ? T.label
                                                : T.heading,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (showVerifiedBadge && r.verified) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.verified_rounded,
                                            size: 16,
                                            color: Sw.accentInk,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  RatingTag(
                                    r.rating,
                                    count: compact ? null : r.reviewCount,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${r.cuisine} · ${r.area} · $fee',
                                style: T.small.fig,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (dish != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 13,
                            color: Sw.accentInk,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Serves ${dish!.name} · ${mk(dish!.price)}',
                              style: T.small.fig.copyWith(
                                color: Sw.text,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _ImageTag extends StatelessWidget {
  const _ImageTag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: T.meta.copyWith(fontWeight: FontWeight.w500, color: Colors.white),
    ),
  );
}

/// Puts a past order back in the cart, asking first if the cart has items.
Future<void> reorderFlow(BuildContext context, Order o) async {
  final s = context.act;
  if (s.cart.isNotEmpty) {
    final ok = await confirmAction(
      context,
      title: 'Replace your cart?',
      body:
          'Your cart has dishes from ${s.cartRestaurant!.name}. Reordering clears them.',
      confirmLabel: 'Replace cart',
    );
    if (!ok || !context.mounted) return;
  }
  s.reorder(o);
  final missing = o.lines.where((l) => !l.item.available).length;
  if (missing > 0) {
    toast(context, '$missing dish is sold out today and was left out');
  }
  go(context, const CartScreen());
}

/// A category as a round icon. The picked one grows into an orange pill
/// with its name, the icon riding in a white disc at its end.
class _CategoryPill extends StatelessWidget {
  const _CategoryPill(
    this.label, {
    this.photo,
    required this.selected,
    required this.onTap,
  });
  final String label;

  /// A food photo for the category; null shows a fork and knife.
  final String? photo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: PressScale(
        scale: 0.94,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          // A photo coin and the name, like a chip in a food app's rail.
          child: AnimatedContainer(
            duration: Sw.med,
            curve: Sw.ease,
            height: 48,
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
            decoration: BoxDecoration(
              color: selected ? Sw.accent : Sw.surface1,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? Colors.transparent : Sw.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? Sw.warmWhite : Sw.surface2,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: photo == null
                      ? Icon(
                          Icons.restaurant_rounded,
                          size: 19,
                          color: selected ? Sw.deepAmber : Sw.text2,
                        )
                      : Image.asset(photo!, fit: BoxFit.cover, cacheWidth: 120),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  maxLines: 1,
                  style: T.label.copyWith(
                    fontSize: 14,
                    color: selected ? Sw.onAccent : Sw.text,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

/// A section title in sentence case, its count beside it, and a quiet
/// "See all" on the right when there is more.
class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, {this.count, this.onSeeAll, this.top = 24});
  final String title;
  final int? count;
  final VoidCallback? onSeeAll;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(Sw.pad, top, onSeeAll == null ? Sw.pad : 8, 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title, style: T.heading.copyWith(fontSize: 18)),
        if (count != null) ...[
          const SizedBox(width: 8),
          Text('$count', style: T.small.fig.copyWith(color: Sw.text3)),
        ],
        const Spacer(),
        if (onSeeAll != null)
          PressScale(
            scale: 0.95,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSeeAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    Text('See all', style: T.small.copyWith(color: Sw.text3)),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: Sw.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One-tap filters above the restaurant list: the sort opens the sheet, the
/// rest toggle in place.
class _QuickFilters extends StatelessWidget {
  const _QuickFilters({
    required this.filters,
    required this.onSort,
    required this.onChanged,
  });
  final _Filters filters;
  final VoidCallback onSort;
  final ValueChanged<_Filters> onChanged;

  @override
  Widget build(BuildContext context) {
    final f = filters;
    final sortLabel = switch (f.sort) {
      _Sort.nearest => 'Sort by',
      _Sort.rating => 'Top rated',
      _Sort.fastest => 'Fastest',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
      child: Row(
        spacing: 8,
        children: [
          _Chip(
            sortLabel,
            icon: Icons.swap_vert_rounded,
            trailing: Icons.keyboard_arrow_down_rounded,
            on: f.sort != _Sort.nearest,
            onTap: onSort,
          ),
          _Chip(
            'Open now',
            on: f.openNow,
            onTap: () => onChanged(f.copy(openNow: !f.openNow)),
          ),
          _Chip(
            'Free delivery',
            on: f.freeDelivery,
            onTap: () => onChanged(f.copy(freeDelivery: !f.freeDelivery)),
          ),
          _Chip(
            'Rating 4.5+',
            icon: Icons.star_rounded,
            on: f.topRated,
            onTap: () => onChanged(f.copy(topRated: !f.topRated)),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
    this.label, {
    required this.on,
    required this.onTap,
    this.icon,
    this.trailing,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final ink = on ? Sw.onAccent : Sw.text;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: PressScale(
        scale: 0.95,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: Sw.fast,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: on ? Sw.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: on ? Colors.transparent : Sw.lineStrong,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: on ? ink : Sw.text2),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: T.small.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 2),
                  Icon(trailing, size: 16, color: on ? ink : Sw.text2),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
