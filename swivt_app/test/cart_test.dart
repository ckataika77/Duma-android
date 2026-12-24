import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/data/models.dart';

import 'server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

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

  test(
    'a chosen time goes with the cart, and is kept through changes',
    () async {
      final noon = DateTime.utc(2099, 5, 4, 10);
      s.signedIn = true;
      // Chosen on the restaurant's page, before anything is added.
      await s.setWhen(kitchen, noon);
      s.addToCart(line(first));
      expect(await s.cartSaved, isNull);
      expect(s.cartNow!['when'], '2099-05-04T10:00:00Z');
      s.setMode(Fulfilment.pickup);
      await s.cartSaved;
      expect((s.when, s.cartNow!['when']), (noon, '2099-05-04T10:00:00Z'));

      // One the branch can't make is put back, and said.
      expect(
        await s.setWhen(kitchen, DateTime.utc(2098)),
        contains('isn’t available'),
      );
      expect(s.when, noon);
      expect(await s.setWhen(kitchen, null), isNull);
      expect(s.cartNow!['when'], isNull);
    },
  );

  test('a time that has gone doesn’t lose a guest’s dishes', () async {
    s.addToCart(line(first));
    s.when = DateTime.utc(2098);
    s.signedIn = true;
    s.setQty(s.cart.single, 2);
    expect(await s.cartSaved, contains('Choose another'));
    expect((s.cart.single.qty, s.when), (2, null));
    expect((s.cartNow!['lines'] as List<Json>).single['quantity'], 2);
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
