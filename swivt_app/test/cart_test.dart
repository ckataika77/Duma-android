import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/data/models.dart';
import 'package:swivt_app/data/store.dart';

/// Keeps one cart and the addresses the way the API does: a version that
/// every change must name, and prices of its own.
class CartServer extends AppStore {
  Json? cartNow;
  final saved = <Json>[];
  final sent = <String>[];
  int _ids = 100;

  /// What the next call fails with.
  Object? failure;

  /// Dishes that are refused.
  final refused = <int>{};
  bool offline = false;

  @override
  Future<Json> account(String method, String path, [Json? body]) async {
    final at = path.split('?').first;
    sent.add('$method $at');
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (offline) throw Exception('offline');
    final fail = failure;
    if (fail != null && method != 'GET') {
      failure = null;
      throw fail;
    }
    if (at.startsWith('me/addresses')) return _addresses(method, at, body);
    if (method == 'GET') return {'data': _view()};
    final c = cartNow;
    if (body!['version'] != c?['version']) {
      throw const ApiException(409, 'Changed.', 'stale_resource');
    }
    final lines = c?['lines'] as List<Json>? ?? [];
    final id = int.tryParse(at.split('/').last);
    switch ('$method ${at.split('/').take(2).join('/')}') {
      case 'PUT cart':
        final same = c?['branch'] == body['branch_id'];
        cartNow = {
          'version': same ? c!['version'] + 1 : 1,
          'branch': body['branch_id'],
          'channel': body['channel'],
          'lines': same ? lines : <Json>[],
        };
        return {'data': _view()};
      case 'DELETE cart':
        cartNow = null;
        return {};
      case 'POST cart/lines':
        if (refused.contains(body['item_id'])) {
          throw const ApiException(422, 'Sold out.', 'selection_not_valid');
        }
        lines.add({...body, 'id': ++_ids});
      case 'PATCH cart/lines':
        lines.firstWhere((l) => l['id'] == id).addAll(body);
      case 'DELETE cart/lines':
        lines.removeWhere((l) => l['id'] == id);
    }
    c!['version'] = c['version'] + 1;
    return {'data': _view()};
  }

  Json _addresses(String method, String path, Json? body) {
    if (method == 'GET') return {'data': saved};
    final id = int.tryParse(
      path.split('/')[2 < path.split('/').length ? 2 : 1],
    );
    if (method == 'DELETE') {
      saved.removeWhere((a) => a['id'] == id);
      return {};
    }
    final a = {...body!, 'id': ++_ids, 'is_default': saved.isEmpty};
    saved.add(a);
    return {'data': a};
  }

  Json? _view() {
    final c = cartNow;
    return c == null
        ? null
        : {
            'version': c['version'],
            'channel': c['channel'],
            'restaurant': {'slug': 'new-place', 'name': 'New Place'},
            'branch': {'id': c['branch'], 'name': 'Area 3'},
            'lines': [
              for (final l in c['lines'] as List<Json>)
                {
                  'id': l['id'],
                  'item': {'id': l['item_id'], 'name': 'Dish'},
                  'variant': {'id': l['variant_id'], 'name': 'Size'},
                  'modifiers': [
                    for (final m in l['modifiers'] as List)
                      {
                        'group': {'id': m['group_id'], 'name': 'Sides'},
                        'options': [
                          for (final o in m['option_ids'] as List)
                            {'id': o, 'name': 'Option'},
                        ],
                      },
                  ],
                  'quantity': l['quantity'],
                  'instructions': l['instructions'],
                  'unit_price_minor': 450000,
                  'line_total_minor': 450000 * (l['quantity'] as int),
                  'refusal': null,
                },
            ],
            'quote': {
              'minimum_order_minor': 100000,
              'branch': {'accepting': true, 'reason': null},
              'delivery': null,
            },
          };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  const kitchen = Restaurant(
    id: 'new-place',
    name: 'New Place',
    cuisine: 'Pizza',
    area: 'Area 3',
    about: '',
    etaMin: 20,
    etaMax: 30,
    deliveryFee: 1000,
    minOrder: 1000,
    distanceKm: 1,
    opens: '08:00',
    closes: '20:00',
    kind: DishKind.pizza,
    categoryIds: ['pizza'],
    seed: 1,
    branchPath: 'new-place/branches/4',
  );
  const chips = Option('Chips', 500, 71);
  const large = Option('Large', 1000, 2);
  MenuItem dish(int id) => MenuItem(
    id: 'api-$id',
    restaurantId: 'new-place',
    section: 'Plates',
    name: 'Dish $id',
    description: '',
    price: 3000,
    kind: DishKind.pizza,
    seed: id,
    apiId: id,
    variantId: 1,
    sizes: const [Option('Small', 0, 1), large],
    groups: const [
      OptionGroup('Sides', [chips], id: 7, max: 1),
    ],
  );
  late MenuItem first, second;
  late CartServer s;

  setUp(() {
    first = dish(9);
    second = dish(10);
    restaurants = [kitchen];
    otherRestaurants = [];
    menu = [first, second];
    s = CartServer();
  });
  tearDown(() {
    s.dispose();
    restaurants = demoRestaurants;
    menu = demoMenu;
  });

  CartLine line(MenuItem m, {int qty = 1}) =>
      CartLine(item: m, size: large, extras: const [chips], qty: qty);

  test('a guest’s cart stays on the phone', () async {
    s.addToCart(line(first));
    expect(await s.cartSaved, isNull);
    expect(s.sent, isEmpty);
    expect(s.subtotal, 4500);
  });

  test('changes go to the account one at a time, with its version', () async {
    s.signedIn = true;
    s.addToCart(line(first, qty: 2));
    expect(await s.cartSaved, isNull);
    expect(s.sent, ['GET cart', 'PUT cart', 'POST cart/lines']);
    final sent = (s.cartNow!['lines'] as List<Json>).single;
    expect(sent['item_id'], 9);
    expect(sent['variant_id'], 2);
    expect(sent['modifiers'], [
      {
        'group_id': 7,
        'option_ids': [71],
      },
    ]);

    // Quick taps become one change.
    s.sent.clear();
    s.setQty(s.cart.single, 3);
    s.setQty(s.cart.single, 4);
    expect(await s.cartSaved, isNull);
    expect(s.sent, ['PATCH cart/lines/101']);
    expect((s.cartNow!['lines'] as List<Json>).single['quantity'], 4);

    s.sent.clear();
    s.setMode(Fulfilment.pickup);
    await s.cartSaved;
    expect(s.cartNow!['channel'], 'pickup');
    expect(s.minOrder, 1000);

    s.setQty(s.cart.single, 0);
    await s.cartSaved;
    expect(s.cartNow, isNull);
  });

  test('a dish that is refused is left out, and the rest are kept', () async {
    s.signedIn = true;
    s.refused.add(10);
    s.addToCart(line(second));
    s.addToCart(line(first));
    expect(await s.cartSaved, contains('Sold out.'));
    expect(s.cart.single.item, first);
  });

  test('a cart changed elsewhere is shown instead of overwritten', () async {
    s.signedIn = true;
    s.addToCart(line(first));
    await s.cartSaved;
    (s.cartNow!['lines'] as List<Json>).single['quantity'] = 5;
    s.cartNow!['version'] = 50;
    s.setQty(s.cart.single, 2);
    expect(await s.cartSaved, contains('another device'));
    expect(s.cart.single.qty, 5);
    s.setQty(s.cart.single, 6);
    expect(await s.cartSaved, isNull);
  });

  test('offline, a change is put back', () async {
    s.signedIn = true;
    s.addToCart(line(first));
    await s.cartSaved;
    s.offline = true;
    s.setQty(s.cart.single, 3);
    s.addToCart(line(second));
    expect(await s.cartSaved, contains('connection'));
    expect(s.cart.single.qty, 1);
    s.offline = false;
    s.setQty(s.cart.single, 2);
    expect(await s.cartSaved, isNull);
    expect((s.cartNow!['lines'] as List<Json>).single['quantity'], 2);
  });

  test('a guest’s dishes join what the account already had', () async {
    Json had(int id, int item) => {
      'id': id,
      'item_id': item,
      'variant_id': 2,
      'modifiers': [
        {
          'group_id': 7,
          'option_ids': [71],
        },
      ],
      'quantity': 1,
      'instructions': null,
    };
    s.cartNow = {
      'version': 7,
      'branch': 4,
      'channel': 'delivery',
      'lines': [had(1, 9), had(2, 10)],
    };
    s.addToCart(line(first, qty: 2));
    s.signedIn = true;
    await s.refreshQuote();
    expect({for (final l in s.cart) l.item.apiId: l.qty}, {9: 3, 10: 1});
    expect((s.cartNow!['lines'] as List<Json>).first['quantity'], 3);
  });

  test('signing out empties the phone, not the account', () async {
    s.signedIn = true;
    s.addToCart(line(first));
    await s.cartSaved;
    s.signOut();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(s.cart, isEmpty);
    expect(s.cartNow, isNotNull);
  });

  test('addresses saved before signing in move to the account', () async {
    await s.saveAddress(
      const Address(
        id: 'a1',
        label: 'Home',
        line: '',
        area: 'Area 3',
        at: LatLng(-13.98, 33),
      ),
    );
    s.signedIn = true;
    await s.loadAddresses();
    expect(s.saved.single['address_line'], 'Area 3');
    expect(s.address?.apiId, s.saved.single['id']);
    expect((s.address!.line, s.address!.isDefault), ('', true));
    await s.deleteAddress(s.address!.id);
    expect(s.saved, isEmpty);
    expect(s.addresses, isEmpty);
  });
}
