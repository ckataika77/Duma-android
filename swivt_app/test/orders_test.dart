import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/data/models.dart';
import 'package:swivt_app/data/orders.dart';
import 'package:swivt_app/data/store.dart';
import 'package:swivt_app/screens/cart.dart';
import 'package:swivt_app/screens/checkout.dart';
import 'package:swivt_app/screens/order_screen.dart';
import 'package:swivt_app/screens/orders.dart';
import 'package:swivt_app/screens/payment.dart';
import 'package:swivt_app/screens/restaurant.dart';
import 'package:swivt_app/theme/theme.dart';
import 'package:swivt_app/widgets/slide_confirm.dart';
import 'package:swivt_app/widgets/ui.dart';

import 'server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  late CartServer s;
  setUp(() {
    restaurants = [kitchen];
    otherRestaurants = [];
    menu = [dish(9), dish(10)];
    s = CartServer()
      ..signedIn = true
      ..phoneVerified = true
      ..phone = '+265 88 123 4567';
  });
  tearDown(() {
    restaurants = demoRestaurants;
    menu = demoMenu;
  });

  Future<void> fill() async {
    s.browsing = Fulfilment.pickup;
    s.addToCart(CartLine(item: dish(9), size: large, extras: const [chips]));
    await s.cartSaved;
  }

  Future<Order> buy({bool online = false, int total = 4500}) =>
      s.checkout(phone: '', online: online, total: total);

  group('ordering', () {
    test('sends the cart and its total, then empties it', () async {
      await fill();
      s.note = 'No onions';
      final o = await buy();
      expect(
        (o.status, o.total, o.mode),
        (OrderStatus.pending, 4500, Fulfilment.pickup),
      );
      expect(s.placed.single['note'], 'No onions');
      expect((s.cart.length, s.note, s.activeOrders.length), (0, '', 1));
    });

    test('without an answer, trying again doesn’t order twice', () async {
      await fill();
      s.loseAnswer = true;
      await expectLater(
        buy(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('won’t be done twice'),
          ),
        ),
      );
      expect(s.cart, isNotEmpty);
      await buy();
      expect(s.placed, hasLength(1));
      expect(s.keys, hasLength(2));
      expect(s.keys.toSet(), hasLength(1));
      expect(s.keys.first, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
    });

    test('a new price is shown before it is agreed to', () async {
      await fill();
      s.price = 500000;
      await expectLater(
        buy(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('price has changed'),
          ),
        ),
      );
      expect(s.total(s.mode), 5000);
      expect(s.placed, isEmpty);
      await buy(total: 5000);
      expect(s.placed, hasLength(1));
    });
  });

  test('changes made by the restaurant are noticed', () async {
    s.placed.add(order());
    await s.loadOrders();
    expect((s.activeOrders.length, s.unread), (1, 0));
    await s.readOrder('REF1');
    s.move(s.placed.single, 'accepted');
    await s.loadOrders();
    // What was read before it moved on isn't shown as current.
    expect(s.orders.single.detail, isNull);
    expect(s.notifications.single.title, 'Accepted by New Place');
    expect(s.notifications.single.reference, 'REF1');
  });

  test('a picked-up order is over for pickup, on its way for delivery', () {
    final pickup = Order.fromApi(order(status: 'picked_up', channel: 'pickup'));
    final delivery = Order.fromApi(order(status: 'picked_up'));
    expect((pickup.active, pickup.headline), (false, 'Collected'));
    expect((delivery.active, delivery.headline), (true, 'On its way to you'));
  });

  test('every status the API has is understood', () {
    for (final status in OrderStatus.values) {
      for (final channel in ['delivery', 'pickup']) {
        // Food that is collected is never delivered.
        if (channel == 'pickup' && status.index >= 6 && status.index < 8) {
          continue;
        }
        final o = Order.fromApi(order(status: status.api, channel: channel));
        expect(o.steps, contains(status), reason: '${status.api} $channel');
        expect(o.progress, inInclusiveRange(0, 1));
      }
    }
  });

  test('ordering again fills the cart with what is on the menu', () async {
    final o = order();
    (o['lines'] as List).add({
      ...(o['lines'] as List).first as Json,
      'item': {'id': 77, 'name': 'Gone'},
    });
    s.placed.add(o);
    await s.loadOrders();
    expect(await s.reorder(s.orders.single), 1);
    await s.cartSaved;
    expect(s.cart.single.item.apiId, 9);
    expect(s.cart.single.detail, 'Large · Chips');
  });

  test('the network is guessed from the number', () {
    expect(Network.ofPhone('+265 88 123 4567'), Network.mpamba);
    expect(Network.ofPhone('0891234567'), Network.mpamba);
    expect(Network.ofPhone('+265 99 123 4567'), Network.airtel);
  });

  test('times are shown on Malawi’s clock and sent in UTC', () {
    final t = DateTime.parse('2026-12-24T22:30:00Z');
    expect(timeToApi(t), '2026-12-24T22:30:00Z');
    expect(
      Order.fromApi(order(when: '2099-12-24T22:30:00Z')).when,
      'for Fri 25 Dec, 00:30',
    );
  });

  test('the key goes out with the request', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    String? key;
    server.listen((r) async {
      key = r.headers.value('Idempotency-Key');
      r.response.write(jsonEncode({'data': 1}));
      await r.response.close();
    });
    await HttpOverrides.runWithHttpOverrides(
      () => apiSend('POST', 'checkout', body: {}, key: 'k' * 20),
      _To(server.port),
    );
    expect(key, 'k' * 20);
  });

  // ───────────────────────── Screens

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Brightness brightness = Brightness.light,
  }) async {
    Sw.use(brightness);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildSwivtTheme(), home: page),
      ),
    );
    await settle(tester);
  }

  /// Ends what is still waiting on screen.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  Future<void> slide(WidgetTester tester) async {
    await tester.timedDragFrom(
      tester.getTopLeft(find.byType(SlideToConfirm)) + const Offset(30, 29),
      const Offset(300, 0),
      const Duration(milliseconds: 300),
    );
    await settle(tester);
  }

  testWidgets('checkout: paid with mobile money, then followed', (
    tester,
  ) async {
    s.browsing = Fulfilment.pickup;
    s.addToCart(CartLine(item: dish(9), size: large, extras: const [chips]));
    await show(tester, const CheckoutScreen());
    expect(find.text('Pick up from'), findsOneWidget);
    expect(find.text('+265 88 123 4567'), findsOneWidget);

    await tester.tap(find.text('Note for the restaurant'));
    await settle(tester);
    await tester.enterText(find.byType(SwField), 'No onions');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('No onions'), findsOneWidget);

    await tester.tap(find.text('Cash'));
    await settle(tester);
    await tester.tap(find.text('Airtel Money or TNM Mpamba'));
    await settle(tester);
    await slide(tester);

    // Straight to paying, on the network the number is on.
    expect(find.byType(PaymentScreen), findsOneWidget);
    expect(find.text('Pay MK 4,500'), findsOneWidget);
    expect(s.placed.single['note'], 'No onions');
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.text('Check your phone'), findsOneWidget);
    final p = s.placed.single['payment'] as Json;
    expect(p['charges'][0]['network'], 'tnm_mpamba');
    expect(find.text('Waiting for your payment'), findsOneWidget);
    expect(find.text('Ending 4567'), findsOneWidget);
    expect(find.text('Pay now'), findsNothing);

    // Turned down there, then paid: the page finds out by itself.
    p['charges'][0]['status'] = 'failed';
    p['can_pay'] = true;
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('didn’t go through'), findsOneWidget);
    p['charges'][0]['status'] = 'paid';
    p['status'] = 'paid';
    s.move(s.placed.single, 'pending');
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.text('Payment received'), findsOneWidget);

    // It closes by itself, onto the order.
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsNothing);
    expect(find.text('Paid MK 4,500'), findsOneWidget);
    expect(find.text('Waiting for New Place to accept'), findsOneWidget);
    await close(tester);
  });

  testWidgets('leaving before paying keeps the order, or puts it back', (
    tester,
  ) async {
    s.browsing = Fulfilment.pickup;
    s.addToCart(CartLine(item: dish(9), size: large, extras: const [chips]));
    await show(tester, const CheckoutScreen());
    await tester.tap(find.text('Cash'));
    await settle(tester);
    await tester.tap(find.text('Airtel Money or TNM Mpamba'));
    await settle(tester);
    expect(find.textContaining('Slide to payment'), findsOneWidget);
    await slide(tester);
    expect(find.byType(PaymentScreen), findsOneWidget);
    expect(s.cart, isEmpty);

    // Closing the sheet stays on paying.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('This order isn’t paid yet'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(PaymentScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.text('Pay later'));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsNothing);
    expect(s.placed.single['status'], 'awaiting_payment');

    // From the order's own page this time.
    final change = find.widgetWithText(SwButton, 'Change my order');
    await tester.scrollUntilVisible(change, 200);
    await settle(tester);
    await tester.tap(change);
    await settle(tester);
    await tester.tap(change.last);
    await settle(tester);
    expect(s.placed.single['status'], 'cancelled');
    expect(find.byType(CartScreen), findsOneWidget);
    expect(s.cart, isNotEmpty);
    await close(tester);
  });

  testWidgets('an empty cart leads to the order that isn’t paid', (
    tester,
  ) async {
    s.placed.add(order(online: true, status: 'awaiting_payment'));
    s.loadOrders();
    await show(tester, const CartScreen());
    expect(find.textContaining('placed but not paid yet'), findsOneWidget);
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsOneWidget);
    await close(tester);
  });

  test('an order that was paid meanwhile isn’t changed', () async {
    final o = order(online: true, status: 'awaiting_payment');
    s.placed.add(o);
    final seen = await s.readOrder('REF1');
    s.move(o, 'pending');
    await expectLater(s.changeOrder(seen), throwsA(isA<ApiException>()));
    expect(o['status'], 'pending');
    expect(s.cart, isEmpty);
  });

  testWidgets('a try from another number isn’t swapped for the account’s', (
    tester,
  ) async {
    final o = order(online: true, status: 'awaiting_payment');
    (o['payment']['charges'] as List).add(<String, dynamic>{
      'status': 'failed',
      'network': 'airtel_money',
      'phone_last4': '9999',
    });
    s.placed.add(o);
    await show(tester, const PaymentScreen(reference: 'REF1'));
    expect(find.textContaining('ending 9999'), findsOneWidget);
    expect(find.text('+265 88 123 4567'), findsNothing);
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.text('Enter the number to pay from'), findsOneWidget);
    expect((o['payment']['charges'] as List), hasLength(1));
    await close(tester);
  });

  testWidgets('an unpaid order opens paying, and leaving it shows the order', (
    tester,
  ) async {
    s.placed.add(order(online: true, status: 'awaiting_payment'));
    s.loadOrders();
    await show(tester, const Scaffold(body: OrdersScreen()));
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsOneWidget);
    await tester.tap(find.byType(BackChip));
    await settle(tester);
    await tester.tap(find.text('Pay later'));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsNothing);
    expect(find.text('Pay MK 5,500'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^Pay before \d\d:\d\d and')),
      findsOneWidget,
    );
    // The order's own button goes back to it.
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.byType(PaymentScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('paying says when it is late, being checked or closed', (
    tester,
  ) async {
    final o = order(online: true, status: 'awaiting_payment');
    final p = o['payment'] as Json;
    s.placed.add(o);
    p['expires_at'] = '2020-01-01T00:00:00Z';
    p['can_pay'] = false;
    await show(tester, const PaymentScreen(reference: 'REF1'));
    expect(find.text('The time to pay has run out'), findsOneWidget);
    expect(find.text('Pay now'), findsNothing);
    p['status'] = 'verifying';
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('Don’t pay again'), findsOneWidget);
    p['status'] = 'closed';
    s.move(o, 'cancelled');
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.text('This order is closed'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a phone whose clock is ahead can still pay', (tester) async {
    final o = order(online: true, status: 'awaiting_payment');
    // Past on this phone, while the API still takes the payment.
    (o['payment'] as Json)['expires_at'] = '2020-01-01T00:00:00Z';
    s.placed.add(o);
    await show(tester, const OrderScreen(reference: 'REF1'));
    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.text('The time to pay has run out'), findsNothing);
    expect(find.text('Time left to pay'), findsNothing);

    // Leaving still says the order isn't paid.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Pay later'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tester.tap(find.text('Pay now'));
    await settle(tester);
    expect(find.text('Check your phone'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a payment that can’t be read says so', (tester) async {
    await show(tester, const PaymentScreen(reference: 'NOPE'));
    expect(find.text('We can’t find this order'), findsOneWidget);
    await close(tester);
  });

  testWidgets('checkout: only cash once the restaurant can’t be paid online', (
    tester,
  ) async {
    s.browsing = Fulfilment.pickup;
    s.addToCart(CartLine(item: dish(9), size: large));
    await show(tester, const CheckoutScreen());
    await tester.tap(find.text('Cash'));
    await settle(tester);
    await tester.tap(find.text('Airtel Money or TNM Mpamba'));
    await settle(tester);
    s.failure = const ApiException(
      422,
      'Paying online isn’t available.',
      'online_payment_unavailable',
    );
    await slide(tester);
    expect(find.text('Cash'), findsOneWidget);
    await slide(tester);
    expect(find.text('Order placed'), findsOneWidget);
    expect(s.placed.single['payment_method'], 'cash');
    await close(tester);
  });

  testWidgets('a closed place is ordered from for later', (tester) async {
    final asked = <Uri>[];
    late HttpServer server;
    await tester.runAsync(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        asked.add(r.uri);
        final slots = r.uri.path.endsWith('order-slots');
        if (!slots) r.response.statusCode = 404;
        r.response.write(
          jsonEncode({
            'message': 'No.',
            'data': {
              'slots': [
                {'scheduled_for': '2099-05-04T10:00:00Z'},
                {'scheduled_for': '2099-05-04T10:15:00Z'},
              ],
            },
          }),
        );
        await r.response.close();
      });
    });
    HttpOverrides.global = _To(server.port);
    Future<void> answer() async {
      // The request goes on a step each time the screen's clock moves.
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final shut = Restaurant(
      id: kitchen.id,
      name: kitchen.name,
      cuisine: '',
      area: kitchen.area,
      about: '',
      etaMin: 20,
      etaMax: 30,
      deliveryFee: 0,
      minOrder: 0,
      distanceKm: 1,
      opens: '08:00',
      closes: '20:00',
      kind: DishKind.pizza,
      categoryIds: const [],
      seed: 1,
      open: false,
      takesLater: true,
      branchPath: kitchen.branchPath,
    );
    restaurants = [shut];
    s.browsing = Fulfilment.pickup;
    await show(tester, RestaurantScreen(restaurant: shut));
    await tester.scrollUntilVisible(
      find.text('Closed now. Order for later'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Closed now. Order for later'));
    await answer();
    expect(asked.first.path, endsWith('new-place/branches/4/order-slots'));
    expect(asked.first.queryParameters['channel'], 'pickup');
    expect(asked.first.queryParameters.containsKey('lat'), isFalse);
    expect(
      asked.first.queryParameters['date'],
      matches(RegExp(r'^\d{4}-\d\d-\d\d$')),
    );

    // The time is Malawi's, and the page then shows that time's menu.
    await tester.tap(find.text('12:15'));
    await answer();
    expect(find.text('For Mon 4 May, 12:15'), findsOneWidget);
    expect(asked.last.queryParameters['scheduled_for'], '2099-05-04T10:15:00Z');
    s.addToCart(CartLine(item: dish(9), size: large));
    await settle(tester);
    expect(s.cartNow!['when'], '2099-05-04T10:15:00Z');
    await close(tester);
    await tester.runAsync(() => server.close(force: true));
  });

  testWidgets('checkout: a contact must be confirmed first', (tester) async {
    s.phoneVerified = false;
    s.browsing = Fulfilment.pickup;
    s.addToCart(CartLine(item: dish(9), size: large));
    await show(tester, const CheckoutScreen(), brightness: Brightness.dark);
    expect(find.text('Confirm now'), findsOneWidget);
    await slide(tester);
    expect(s.placed, isEmpty);
    await close(tester);
  });

  testWidgets('an order is cancelled, or says why it can’t be', (tester) async {
    s.placed.add(order());
    await show(tester, const OrderScreen(reference: 'REF1'));
    final cancel = find.widgetWithText(SwButton, 'Cancel order');
    await tester.scrollUntilVisible(cancel, 200);
    await settle(tester);
    await tester.tap(cancel);
    await settle(tester);
    // The restaurant got there first.
    s.move(s.placed.single, 'accepted');
    await tester.tap(cancel.last);
    await settle(tester);
    expect(find.textContaining('can’t be cancelled'), findsOneWidget);
    expect(s.orders.single.status, OrderStatus.accepted);
    await close(tester);
  });

  testWidgets('a cancelled order says what was written and what comes back', (
    tester,
  ) async {
    final o = order(online: true);
    s.move(o, 'pending');
    s.move(o, 'rejected', reason: 'Out of chicken');
    o['payment']
      ..['status'] = 'paid'
      ..['refunds'] = [
        {
          'reference': 'r',
          'amount_minor': 550000,
          'reason': 'order_rejected',
          'status': 'owed',
        },
      ];
    s.placed.add(o);
    await show(tester, const OrderScreen(reference: 'REF1'));
    expect(find.text('The restaurant wrote: Out of chicken'), findsOneWidget);
    expect(find.text('Refund of MK 5,500'), findsOneWidget);
    expect(find.textContaining('On its way to the number'), findsOneWidget);
    expect(find.text('Cancel order'), findsNothing);
    await close(tester);
  });

  testWidgets('an order that isn’t there says so', (tester) async {
    await show(tester, const OrderScreen(reference: 'NOPE'));
    expect(find.text('We can’t find this order'), findsOneWidget);
    await close(tester);
  });

  for (final brightness in Brightness.values) {
    testWidgets('the orders tab lists what the account has, $brightness', (
      tester,
    ) async {
      s.placed.addAll([
        order(when: '2099-05-04T10:00:00Z'),
        order(reference: 'REF2', status: 'delivered'),
      ]);
      s.loadOrders();
      await show(
        tester,
        const Scaffold(body: OrdersScreen()),
        brightness: brightness,
      );
      expect(find.text('For Mon 4 May, 12:00'), findsWidgets);
      await tester.tap(find.text('Past'));
      await settle(tester);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Reorder'), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('orders that don’t load can be tried again', (tester) async {
    s.offline = true;
    s.loadOrders();
    await show(tester, const Scaffold(body: OrdersScreen()));
    expect(find.text('Your orders didn’t load'), findsOneWidget);
    s.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('No orders on the way'), findsOneWidget);
    await close(tester);
  });
}

/// Sends every request to a server in the test.
class _To extends HttpOverrides {
  _To(this.port);
  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}
