import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/data/models.dart';

Json card(String slug, String name, {bool open = true}) => {
  'slug': slug,
  'name': name,
  'description': null,
  'logo_url': null,
  'cover_url': 'http://localhost:8000/storage/c.webp',
  'phone': null,
  'cuisines': [
    {'slug': 'seafood', 'name': 'Seafood'},
  ],
  'best_branch': {
    'id': 4,
    'name': 'Area 3',
    'city': 'Lilongwe',
    'phone': null,
    'availability': {
      'delivery': {'accepting': open},
      'closes_at': open ? '2026-12-18T19:30:00Z' : null,
      'next_opens_at': open ? null : '2026-12-19T05:00:00Z',
    },
    'delivery_quote': {
      'distance_m': 3400,
      'fee_minor': 200000,
      'minimum_order_minor': 800000,
      'estimated_minutes': 30,
    },
  },
};

Json variant(String name, int price, {bool available = true}) => {
  'name': name,
  'price_minor': price,
  'available': available,
};

Json menuOf(List<Json> variants, {bool inWindow = true}) => {
  'modifier_groups': [
    {
      'id': 7,
      'name': 'Sides',
      'min_selections': 1,
      'max_selections': 2,
      'options': [
        {'id': 71, 'name': 'Chips', 'price_minor': 120000, 'available': true},
        {'id': 72, 'name': 'Salad', 'price_minor': 90000, 'available': false},
      ],
    },
  ],
  'categories': [
    {
      'name': 'Plates',
      'in_window': inWindow,
      'items': [
        {
          'id': 9,
          'name': 'Usipa',
          'description': null,
          'allergen_info': 'Contains fish',
          'image': null,
          'available': true,
          'variants': variants,
          'modifier_group_ids': [7],
        },
      ],
    },
  ],
};

void main() {
  test('a restaurant takes its branch location, as a number or as text', () {
    Json at(Object? lat, Object? lng) {
      final c = card('kips', 'Kips');
      (c['best_branch'] as Json).addAll({'latitude': lat, 'longitude': lng});
      return c;
    }

    const spot = LatLng(-13.9833, 33.7741);
    expect(restaurantFromApi(at(-13.9833, 33.7741)).at, spot);
    expect(restaurantFromApi(at('-13.9833', '33.7741')).at, spot);
    expect(restaurantFromApi(at(null, null)).at, isNull);
  });

  test('categories are the API’s cuisines that a restaurant has', () {
    final list = categoriesFrom(
      [
        {'slug': 'pizza', 'name': 'Pizza'},
        {'slug': 'seafood', 'name': 'Seafood'},
        {'slug': 'vegan', 'name': 'Vegan'},
      ],
      [restaurantFromApi(card('new-place', 'New Place'))],
    );
    expect(list.map((c) => (c.id, c.name)), [('seafood', 'Seafood')]);
    expect(categoryFor('brand-new', 'Brand new').name, 'Brand new');
  });

  test('a delivery quote gives the fee and minimum, or a refusal', () {
    final q = quoteFromApi({
      'eligible': true,
      'reason': null,
      'distance_m': 1100,
      'fee_minor': 120000,
      'minimum_order_minor': 400000,
      'estimated_minutes': 20,
    });
    expect((q.eligible, q.fee, q.minOrder), (true, 1200, 4000));
    final no = quoteFromApi({
      'eligible': false,
      'reason': 'outside_delivery_zones',
      'distance_m': 90000,
      'fee_minor': null,
      'minimum_order_minor': null,
      'estimated_minutes': null,
    });
    expect(no.eligible, isFalse);
  });

  test('reads money, distance and Malawi times from a card', () {
    final r = restaurantFromApi(card('new-place', 'New Place'));
    expect(r.id, 'new-place');
    expect(r.deliveryFee, 2000);
    expect(r.minOrder, 8000);
    expect(r.distanceKm, 3.4);
    expect(r.closes, '21:30');
    expect(r.categoryIds, ['seafood']);
  });

  test('a closed restaurant says when it opens', () {
    final r = restaurantFromApi(card('new-place', 'New Place', open: false));
    expect(r.open, isFalse);
    expect(r.opens, '07:00');
  });

  test('a bundled restaurant keeps its id and styling', () {
    final r = restaurantFromApi(card('kfc', 'KFC'));
    expect(r.id, 'r6');
    expect(r.cuisine, 'Chicken');
  });

  test('prices sizes on top of the cheapest one in stock', () {
    final r = restaurantFromApi(card('new-place', 'New Place'));
    final m = menuFromApi(
      menuOf([
        variant('Large', 800000),
        variant('Small', 300000, available: false),
        variant('Regular', 650000),
      ]),
      r,
    ).single;
    expect(m.price, 6500);
    expect(
      [for (final s in m.sizes) (s.name, s.price)],
      [('Regular', 0), ('Large', 1500)],
    );
    final sides = m.groups.single;
    expect((sides.id, sides.name, sides.min, sides.max), (7, 'Sides', 1, 1));
    expect(
      [for (final o in sides.options) (o.id, o.name, o.price)],
      [(71, 'Chips', 1200)],
    );
    expect(m.allergens, ['fish']);
    expect(m.available, isTrue);
  });

  test('a dish outside its serving hours or out of stock is unavailable', () {
    final r = restaurantFromApi(card('new-place', 'New Place'));
    final v = variant('Standard', 300000);
    expect(
      menuFromApi(menuOf([v], inWindow: false), r).single.available,
      isFalse,
    );
    final out = variant('Standard', 300000, available: false);
    final m = menuFromApi(menuOf([out]), r).single;
    expect((m.available, m.price), (false, 3000));
  });

  test('the suggested size is kept, and a needed choice that is sold out', () {
    final r = restaurantFromApi(card('new-place', 'New Place'));
    final j = menuOf([
      {...variant('Small', 300000), 'id': 1, 'is_default': false},
      {...variant('Large', 500000), 'id': 2, 'is_default': true},
    ]);
    final m = menuFromApi(j, r).single;
    expect((m.apiId, m.defaultSize?.id), (9, 2));
    ((j['modifier_groups'] as List).first['options'] as List)
            .first['available'] =
        false;
    expect(menuFromApi(j, r).single.available, isFalse);
  });

  test('a place that only offers pickup says so', () {
    final c = card('new-place', 'New Place');
    (c['best_branch'] as Json)
      ..['delivery_quote'] = null
      ..['preparation_minutes'] = 25;
    (c['best_branch']['availability'] as Json)['pickup'] = {'accepting': true};
    final r = restaurantFromApi(c, mode: Fulfilment.pickup);
    expect(
      (r.delivers, r.open, r.etaMin, r.feeText),
      (false, true, 25, 'Pickup only'),
    );
  });

  test('opening hours read by day, with the dates that differ', () {
    final h = hoursFromApi({
      'weekly_hours': [
        {
          'day_of_week': 1,
          'periods': [
            {'opens_at': '08:00', 'closes_at': '20:00'},
          ],
        },
      ],
      'special_hours': {
        'dates': [
          {'date': '2026-12-25', 'closed': true, 'periods': <Json>[]},
        ],
      },
    });
    expect(h.week, hasLength(7));
    expect(h.week.first, ['08:00–20:00']);
    expect(h.week.last, isEmpty);
    expect(h.dates.single.$1, DateTime(2026, 12, 25));
    expect(h.dates.single.$2, isEmpty);
  });

  test('an error about cart lines keeps its code and message', () {
    final e = ApiException.fromBody(
      422,
      '{"message":"Sold out.","code":"selection_not_valid",'
      '"errors":{"lines":[{"line_id":1,"code":"item_unavailable"}]}}',
    );
    expect((e.code, e.message), ('selection_not_valid', 'Sold out.'));
  });

  test('only a development server has its picture links moved', () {
    expect(apiImage('https://cdn.example.com/a.webp'), contains('cdn.example'));
    expect(apiImage('http://127.0.0.1:8000/a.webp'), '$apiUrl/a.webp');
  });
}
