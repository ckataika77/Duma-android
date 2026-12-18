import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';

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
      'options': [
        {'name': 'Chips', 'price_minor': 120000, 'available': true},
        {'name': 'Salad', 'price_minor': 90000, 'available': false},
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
  test('reads money, distance and Malawi times from a card', () {
    final r = restaurantFromApi(card('new-place', 'New Place'));
    expect(r.id, 'new-place');
    expect(r.deliveryFee, 2000);
    expect(r.minOrder, 8000);
    expect(r.distanceKm, 3.4);
    expect(r.closes, '21:30');
    expect(r.categoryIds, ['fish']);
    expect(r.ratingLabel, 'New');
  });

  test('a closed restaurant says when it opens', () {
    final r = restaurantFromApi(card('new-place', 'New Place', open: false));
    expect(r.open, isFalse);
    expect(r.opens, '07:00');
  });

  test('a demo restaurant keeps its id and rating', () {
    final r = restaurantFromApi(card('chambo-co', 'Chambo & Co.'));
    expect(r.id, 'r2');
    expect(r.rating, 4.6);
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
    expect([for (final e in m.extras) (e.name, e.price)], [('Chips', 1200)]);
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

  test('only a development server has its picture links moved', () {
    expect(apiImage('https://cdn.example.com/a.webp'), contains('cdn.example'));
    expect(apiImage('http://127.0.0.1:8000/a.webp'), '$apiUrl/a.webp');
  });
}
