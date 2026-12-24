import 'dart:math';

import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/format.dart';
import 'api.dart';
import 'fake_data.dart';
import 'models.dart';
import 'orders.dart';
import 'trip.dart';

typedef Json = Map<String, dynamic>;

class Catalog {
  const Catalog(this.restaurants, this.menu, this.categories);
  final List<Restaurant> restaurants;
  final List<MenuItem> menu;

  /// The cuisines those restaurants have, in the API's order.
  final List<FoodCategory> categories;
}

/// Every restaurant that delivers to [to], or that food can be picked up from
/// around there, with its menu. Home searches
/// dishes and shows popular ones, so it needs every menu up front: one
/// request each, until the API has a search of its own.
Future<Catalog> fetchCatalog(
  LatLng to, [
  Fulfilment mode = Fulfilment.delivery,
]) async {
  // Food still shows without its categories.
  final cuisines = apiGet('catalog/cuisines')
      .then((r) => r['data'] as List<dynamic>)
      .catchError((Object _) => const <dynamic>[]);
  final cards = <Json>[];
  for (var page = 1, last = 1; page <= last; page++) {
    final reply = await apiGet('catalog/restaurants', {
      'lat': to.latitude.toStringAsFixed(6),
      'lng': to.longitude.toStringAsFixed(6),
      'fulfilment': mode.name,
      'per_page': '100',
      'page': '$page',
    });
    cards.addAll((reply['data'] as List).cast<Json>());
    last = reply['meta']['last_page'] as int;
  }
  final menus = await Future.wait([
    for (final c in cards)
      apiGet(
            'catalog/restaurants/${c['slug']}/branches/${c['best_branch']['id']}/menu',
          )
          .then<Json?>((r) => r['data'] as Json)
          .catchError(
            (Object _) => null,
            // Taken offline since the list was read.
            test: (e) => e is ApiException && e.status == 404,
          ),
  ]);
  final restaurants = <Restaurant>[];
  final menu = <MenuItem>[];
  for (final (i, card) in cards.indexed) {
    if (menus[i] == null) continue;
    final r = restaurantFromApi(card, mode: mode, from: to);
    final items = menuFromApi(menus[i]!, r);
    if (items.isEmpty) continue;
    restaurants.add(r);
    menu.addAll(items);
  }
  return Catalog(
    restaurants,
    menu,
    categoriesFrom(await cuisines, restaurants),
  );
}

/// One branch with its menu, for a cart from a place that isn't in the list
/// around the chosen address.
Future<(Restaurant, List<MenuItem>)> fetchKitchen(
  String slug,
  int branchId,
  LatLng to,
  Fulfilment mode,
) async {
  final path = 'catalog/restaurants/$slug';
  final (kitchen, menu, quote) = await (
    apiGet(path),
    apiGet('$path/branches/$branchId/menu'),
    apiGet('$path/branches/$branchId/delivery-quote', {
          'lat': to.latitude.toStringAsFixed(6),
          'lng': to.longitude.toStringAsFixed(6),
        })
        .then<Object?>((r) => r['data'])
        // A branch that doesn't deliver has no quote.
        .catchError((Object _) => null),
  ).wait;
  final data = menu['data'] as Json;
  final r = restaurantFromApi(
    {
      ...kitchen['data'] as Json,
      'best_branch': {...data['branch'] as Json, 'delivery_quote': quote},
    },
    mode: mode,
    from: to,
  );
  return (r, menuFromApi(data, r));
}

/// What [r] can make at [at], or now when that is null.
Future<List<MenuItem>> fetchMenu(Restaurant r, DateTime? at) async {
  final reply = await apiGet(
    'catalog/restaurants/${r.branchPath}/menu',
    at == null ? null : {'scheduled_for': timeToApi(at)!},
  );
  return menuFromApi(reply['data'] as Json, r);
}

/// The times on [day], a date in Malawi, that [r] can have an order ready to
/// deliver to [to] or be picked up.
Future<List<DateTime>> fetchSlots(
  Restaurant r,
  Fulfilment mode,
  DateTime day,
  LatLng to,
) async {
  final reply = await apiGet(
    'catalog/restaurants/${r.branchPath}/order-slots',
    {
      'channel': mode.name,
      'date': '${day.year}-${two(day.month)}-${two(day.day)}',
      if (mode == Fulfilment.delivery) ...{
        'lat': to.latitude.toStringAsFixed(6),
        'lng': to.longitude.toStringAsFixed(6),
      },
    },
  );
  return [for (final s in reply['data']['slots'] as List) timeFromApi(s)!];
}

/// A branch's opening hours: the week, then the dates that differ.
class OpeningHours {
  const OpeningHours(this.week, this.dates);

  /// Monday first. A day without periods is closed.
  final List<List<String>> week;
  final List<(DateTime, List<String>)> dates;
}

Future<OpeningHours> fetchHours(String branchPath) async =>
    hoursFromApi((await apiGet('catalog/restaurants/$branchPath'))['data']);

OpeningHours hoursFromApi(Json j) {
  List<String> periods(Object? list) => [
    for (final p in (list as List).cast<Json>())
      '${p['opens_at']}–${p['closes_at']}',
  ];
  final days = {
    for (final d in (j['weekly_hours'] as List).cast<Json>())
      d['day_of_week'] as int: periods(d['periods']),
  };
  return OpeningHours(
    [for (var day = 1; day <= 7; day++) days[day] ?? const []],
    [
      for (final d in (j['special_hours']['dates'] as List).cast<Json>())
        (DateTime.parse(d['date'] as String), periods(d['periods'])),
    ],
  );
}

/// The `catalog/cuisines` that at least one of [restaurants] has, so none
/// opens on an empty list.
List<FoodCategory> categoriesFrom(
  List<dynamic> cuisines,
  List<Restaurant> restaurants,
) {
  final used = {for (final r in restaurants) ...r.categoryIds};
  return [
    for (final c in cuisines.cast<Json>())
      if (used.contains(c['slug']))
        categoryFor(c['slug'] as String, c['name'] as String),
  ];
}

/// Asks what delivering from [r] to [to] costs now. Null when [r] has no
/// branch to ask about.
Future<DeliveryQuote?> fetchQuote(Restaurant r, LatLng to) async {
  final path = r.branchPath;
  if (path == null) return null;
  try {
    final reply = await apiGet('catalog/restaurants/$path/delivery-quote', {
      'lat': to.latitude.toStringAsFixed(6),
      'lng': to.longitude.toStringAsFixed(6),
    });
    return quoteFromApi(reply['data'] as Json);
  } on ApiException catch (e) {
    // The branch is gone, or no longer delivers.
    if (e.status == 404 || e.code == 'channel_not_offered') {
      return const DeliveryQuote(eligible: false);
    }
    rethrow;
  }
}

DeliveryQuote quoteFromApi(Json j) => j['eligible'] != true
    ? const DeliveryQuote(eligible: false)
    : DeliveryQuote(
        eligible: true,
        fee: _kwacha(j['fee_minor']),
        minOrder: _kwacha(j['minimum_order_minor']),
      );

String _slug(String name) => name
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

int _kwacha(Object? minor) => ((minor as int) / 100).round();

/// The API may send a coordinate as a number or as text.
LatLng? _point(Object? lat, Object? lng) {
  final y = double.tryParse('$lat'), x = double.tryParse('$lng');
  return y == null || x == null ? null : LatLng(y, x);
}

/// Malawi is two hours ahead of UTC all year.
String? _clock(String? iso) => iso == null
    ? null
    : DateTime.parse(iso)
          .toUtc()
          .add(const Duration(hours: 2))
          .toIso8601String()
          .substring(11, 16);

/// A card from `catalog/restaurants`, asked for with a location.
///
/// The API has no brand styling. A bundled restaurant keeps the app's own, and
/// its id; any other is shown without it.
Restaurant restaurantFromApi(
  Json j, {
  Fulfilment mode = Fulfilment.delivery,
  LatLng? from,
}) {
  final slug = j['slug'] as String;
  final branch = j['best_branch'] as Json;
  final quote = branch['delivery_quote'] as Json?;
  final delivers = quote != null && quote['fee_minor'] != null;
  final at = _point(branch['latitude'], branch['longitude']);
  final availability = branch['availability'] as Json;
  final cuisines = (j['cuisines'] as List).cast<Json>();
  final demo = demoRestaurants.where((r) => _slug(r.name) == slug).firstOrNull;
  final categoryIds = [for (final c in cuisines) c['slug'] as String];
  final eta =
      quote?['estimated_minutes'] as int? ??
      branch['preparation_minutes'] as int? ??
      20;
  return Restaurant(
    id: demo?.id ?? slug,
    name: j['name'] as String,
    cuisine: demo?.cuisine ?? cuisines.firstOrNull?['name'] as String? ?? '',
    area: branch['name'] as String,
    city: branch['city'] as String? ?? 'Lilongwe',
    about: j['description'] as String? ?? '',
    etaMin: eta,
    etaMax: eta + 10,
    deliveryFee: delivers ? _kwacha(quote['fee_minor']) : 0,
    minOrder: _kwacha(quote?['minimum_order_minor'] ?? 0),
    distanceKm: quote?['distance_m'] != null
        ? (quote!['distance_m'] as int) / 1000
        : at != null && from != null
        ? double.parse(distanceKm(from, at).toStringAsFixed(1))
        : 0,
    // The list gives only the next change: closing time while open, opening
    // time while closed.
    opens: _clock(availability['next_opens_at']) ?? demo?.opens ?? '08:00',
    closes: _clock(availability['closes_at']) ?? demo?.closes ?? '20:00',
    kind:
        demo?.kind ??
        demoCategories
            .where((c) => categoryIds.contains(c.id))
            .map((c) => c.kind)
            .firstOrNull ??
        DishKind.rice,
    categoryIds: categoryIds,
    seed: demo?.seed ?? slug.length,
    open: availability[mode.name]['accepting'] as bool,
    phone: branch['phone'] as String? ?? j['phone'] as String? ?? '',
    logo: apiImage(j['logo_url'] as String?),
    nameFont: demo?.nameFont,
    logoBg: demo?.logoBg,
    cover: apiImage(j['cover_url'] as String?),
    branchPath: '$slug/branches/${branch['id']}',
    at: at,
    delivers: delivers,
    takesLater: branch['accepts_scheduled_orders'] == true,
  );
}

/// The dishes in a branch menu reply, in menu order.
List<MenuItem> menuFromApi(Json j, Restaurant r) {
  final groups = {
    for (final g in (j['modifier_groups'] as List).cast<Json>()) g['id']: g,
  };
  return [
    for (final c in (j['categories'] as List).cast<Json>())
      for (final i in (c['items'] as List).cast<Json>()) _item(i, c, groups, r),
  ];
}

MenuItem _item(Json j, Json category, Map<Object?, Json> groups, Restaurant r) {
  final name = j['name'] as String;
  final demo = demoMenu
      .where((m) => m.restaurantId == r.id && m.name == name)
      .firstOrNull;
  final all = (j['variants'] as List).cast<Json>();
  final inStock = all.where((v) => v['available'] as bool).toList();
  // Cheapest first: the app prices a size as an amount on top of the first.
  final variants = (inStock.isEmpty ? all : inStock)
    ..sort(
      (a, b) => (a['price_minor'] as int).compareTo(b['price_minor'] as int),
    );
  final price = _kwacha(variants.first['price_minor']);
  final sizes = [
    if (variants.length > 1)
      for (final v in variants)
        Option(
          v['name'] as String,
          _kwacha(v['price_minor']) - price,
          v['id'] as int?,
        ),
  ];
  final suggested = variants.indexWhere((v) => v['is_default'] == true);
  final choices = [
    for (final id in j['modifier_group_ids'] as List) _group(groups[id]!),
  ];
  final allergens = j['allergen_info'] as String?;
  return MenuItem(
    id: demo?.id ?? 'api-${j['id']}',
    restaurantId: r.id,
    section: category['name'] as String,
    name: name,
    description: j['description'] as String? ?? '',
    price: price,
    kind: demo?.kind ?? r.kind,
    seed: demo?.seed ?? j['id'] as int,
    popular: demo?.popular ?? false,
    available:
        j['available'] as bool &&
        inStock.isNotEmpty &&
        // Nothing can be ordered when what must be chosen is sold out.
        choices.every((g) => g.min <= g.options.length) &&
        category['in_window'] as bool,
    vegetarian: demo?.vegetarian ?? false,
    spicy: demo?.spicy ?? false,
    allergens: [
      if (allergens != null)
        allergens.replaceFirst(
          RegExp(r'^contains:?\s*', caseSensitive: false),
          '',
        ),
    ],
    sizes: sizes,
    defaultSize: sizes.isEmpty || suggested < 0 ? null : sizes[suggested],
    groups: [
      for (final g in choices)
        if (g.options.isNotEmpty) g,
    ],
    image: apiImage((j['image'] as Json?)?['url'] as String?),
    apiId: j['id'] as int,
    variantId: variants.first['id'] as int?,
  );
}

/// What can be chosen now; sold-out options are left out.
OptionGroup _group(Json j) {
  final options = [
    for (final o in (j['options'] as List).cast<Json>())
      if (o['available'] as bool)
        Option(o['name'] as String, _kwacha(o['price_minor']), o['id'] as int?),
  ];
  return OptionGroup(
    j['name'] as String? ?? 'Extras',
    options,
    id: j['id'] as int?,
    min: j['min_selections'] as int? ?? 0,
    max: min(j['max_selections'] as int? ?? options.length, options.length),
  );
}

/// A line of the saved cart, with its dish from the [items] on the menu. One
/// that has left the menu keeps its name, so it can still be shown and removed.
CartLine lineFromApi(Json j, List<MenuItem> items, Restaurant r) {
  final id = j['item']['id'] as int;
  final variant = j['variant'] as Json;
  final chosen = [
    for (final m in (j['modifiers'] as List).cast<Json>())
      for (final o in (m['options'] as List).cast<Json>())
        (m['group'] as Json, o),
  ];
  var item = items.where((m) => m.apiId == id).firstOrNull;
  Option? size;
  if (item != null) {
    size = item.sizes.where((s) => s.id == variant['id']).firstOrNull;
    final known = {
      for (final g in item.groups)
        for (final o in g.options) o.id,
    };
    final sameSize = size != null || item.variantId == variant['id'];
    if (!sameSize || !chosen.every((c) => known.contains(c.$2['id']))) {
      item = null;
    }
  }
  if (item == null) {
    final was = items.where((m) => m.apiId == id).firstOrNull;
    final groups = <int, (String, List<Option>)>{};
    for (final (g, o) in chosen) {
      (groups[g['id'] as int] ??= (
        g['name'] as String,
        [],
      )).$2.add(Option(o['name'] as String, 0, o['id'] as int));
    }
    item = MenuItem(
      id: was?.id ?? 'api-$id',
      restaurantId: r.id,
      section: was?.section ?? '',
      name: j['item']['name'] as String,
      description: was?.description ?? '',
      price: 0,
      kind: was?.kind ?? r.kind,
      seed: was?.seed ?? id,
      available: false,
      image: was?.image,
      apiId: id,
      variantId: variant['id'] as int,
      groups: [
        for (final MapEntry(key: id, value: (name, options)) in groups.entries)
          OptionGroup(name, options, id: id, max: options.length),
      ],
    );
    size = null;
  }
  final ids = {for (final (_, o) in chosen) o['id']};
  return CartLine(
    item: item,
    size: size,
    extras: [
      for (final g in item.groups)
        for (final o in g.options)
          if (ids.contains(o.id)) o,
    ],
    qty: j['quantity'] as int,
    note: j['instructions'] as String? ?? '',
    id: j['id'] as int,
  );
}

/// The choices in a line as the API takes them, in a fixed order so two can
/// be compared.
Json lineToApi(CartLine l) => {
  'variant_id': l.size?.id ?? l.item.variantId,
  'modifiers': [
    for (final g in l.item.groups)
      if (l.extras.any(g.options.contains))
        {
          'group_id': g.id,
          'option_ids': [
            for (final o in g.options)
              if (l.extras.contains(o)) o.id,
          ],
        },
  ],
  'quantity': l.qty,
  'instructions': l.note.isEmpty ? null : l.note,
};

/// Whole kwacha from the API's tambala, or null when it gives no amount.
int? kwachaFromApi(Object? minor) => minor == null ? null : _kwacha(minor);
