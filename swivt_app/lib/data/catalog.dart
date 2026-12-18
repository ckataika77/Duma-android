import 'dart:math';

import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'api.dart';
import 'fake_data.dart';
import 'models.dart';

typedef Json = Map<String, dynamic>;

class Catalog {
  const Catalog(this.restaurants, this.menu);
  final List<Restaurant> restaurants;
  final List<MenuItem> menu;
}

/// Every restaurant that delivers to [to], with its menu. Home searches
/// dishes and shows popular ones, so it needs every menu up front: one
/// request each, until the API has a search of its own.
Future<Catalog> fetchCatalog(LatLng to) async {
  final cards = <Json>[];
  for (var page = 1, last = 1; page <= last; page++) {
    final reply = await apiGet('catalog/restaurants', {
      'lat': to.latitude.toStringAsFixed(6),
      'lng': to.longitude.toStringAsFixed(6),
      'fulfilment': 'delivery',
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
    final r = restaurantFromApi(card);
    final items = menuFromApi(menus[i]!, r);
    if (items.isEmpty) continue;
    restaurants.add(r);
    menu.addAll(items);
  }
  return Catalog(restaurants, menu);
}

const _categoryFor = {
  'malawian': 'local',
  'african': 'local',
  'seafood': 'fish',
  'bbq-and-grill': 'grill',
  'burgers': 'burgers',
  'pizza': 'pizza',
  'chicken': 'chicken',
  'indian': 'curry',
  'bakery': 'bakery',
  'cafe': 'bakery',
  'healthy': 'healthy',
  'vegetarian': 'healthy',
  'noodles': 'noodles',
  'chinese': 'noodles',
};

String _slug(String name) => name
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

int _kwacha(Object? minor) => ((minor as int) / 100).round();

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
/// The API has no ratings, hygiene grades or brand styling yet. A demo
/// restaurant keeps the ones bundled with the app (and its id, which the demo
/// orders use); any other is shown without them.
Restaurant restaurantFromApi(Json j) {
  final slug = j['slug'] as String;
  final branch = j['best_branch'] as Json;
  final quote = branch['delivery_quote'] as Json;
  final availability = branch['availability'] as Json;
  final cuisines = (j['cuisines'] as List).cast<Json>();
  final demo = demoRestaurants.where((r) => _slug(r.name) == slug).firstOrNull;
  final categoryIds = {
    for (final c in cuisines) ?_categoryFor[c['slug']],
  }.toList();
  final eta = quote['estimated_minutes'] as int;
  return Restaurant(
    id: demo?.id ?? slug,
    name: j['name'] as String,
    cuisine: demo?.cuisine ?? cuisines.firstOrNull?['name'] as String? ?? '',
    area: branch['name'] as String,
    city: branch['city'] as String? ?? 'Lilongwe',
    about: j['description'] as String? ?? '',
    rating: demo?.rating ?? 0,
    reviewCount: demo?.reviewCount ?? 0,
    etaMin: eta,
    etaMax: eta + 10,
    deliveryFee: _kwacha(quote['fee_minor']),
    minOrder: _kwacha(quote['minimum_order_minor']),
    distanceKm: (quote['distance_m'] as int) / 1000,
    // The list gives only the next change: closing time while open, opening
    // time while closed. The other one matters only for scheduled orders,
    // which are still simulated.
    opens: _clock(availability['next_opens_at']) ?? demo?.opens ?? '08:00',
    closes: _clock(availability['closes_at']) ?? demo?.closes ?? '20:00',
    kind:
        demo?.kind ??
        categories
            .where((c) => categoryIds.contains(c.id))
            .map((c) => c.kind)
            .firstOrNull ??
        DishKind.rice,
    categoryIds: categoryIds,
    seed: demo?.seed ?? slug.length,
    open: availability['delivery']['accepting'] as bool,
    hygiene: demo?.hygiene ?? '',
    verifiedOn: demo?.verifiedOn ?? '',
    isNew: demo?.isNew ?? false,
    phone: branch['phone'] as String? ?? j['phone'] as String? ?? '',
    logo: apiImage(j['logo_url'] as String?),
    nameFont: demo?.nameFont,
    logoBg: demo?.logoBg,
    cover: apiImage(j['cover_url'] as String?),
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
    // A deal only while the bundled old price is still above the real one.
    wasPrice: max(demo?.wasPrice ?? 0, price) > price ? demo!.wasPrice : null,
    popular: demo?.popular ?? false,
    available:
        j['available'] as bool &&
        inStock.isNotEmpty &&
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
    sizes: [
      if (variants.length > 1)
        for (final v in variants)
          Option(v['name'] as String, _kwacha(v['price_minor']) - price),
    ],
    extras: [
      for (final id in j['modifier_group_ids'] as List)
        for (final o in (groups[id]!['options'] as List).cast<Json>())
          if (o['available'] as bool)
            Option(o['name'] as String, _kwacha(o['price_minor'])),
    ],
    image: apiImage((j['image'] as Json?)?['url'] as String?),
  );
}
