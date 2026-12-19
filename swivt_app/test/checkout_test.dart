import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/data/models.dart';
import 'package:swivt_app/data/store.dart';
import 'package:swivt_app/screens/cart.dart';
import 'package:swivt_app/screens/checkout.dart';
import 'package:swivt_app/screens/home_feed.dart';
import 'package:swivt_app/screens/offers.dart';
import 'package:swivt_app/screens/restaurant.dart';
import 'package:swivt_app/theme/theme.dart';
import 'package:swivt_app/widgets/parallax.dart';
import 'package:swivt_app/widgets/pop_food.dart';
import 'package:swivt_app/widgets/ticket.dart';
import 'package:swivt_app/widgets/ui.dart';

/// Runs animations out. Not pumpAndSettle: the slider's hint never stops.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Ends the store's clock and anything on screen that waits.
Future<void> close(WidgetTester tester, AppStore s) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpWidget(const SizedBox());
  s.dispose();
}

void main() {
  Future<AppStore> open(
    WidgetTester tester,
    Widget page, {
    bool cart = true,
    Brightness brightness = Brightness.light,
  }) async {
    Sw.use(brightness);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = AppStore();
    final soon = DateTime.now().add(const Duration(days: 9));
    s.coupons.addAll([
      Coupon(
        code: 'KARIBU',
        title: 'On your next order',
        type: CouponType.percent,
        value: 20,
        minSpend: 1000,
        expires: soon,
      ),
      Coupon(
        code: 'BIGFEAST',
        title: 'For a table of friends',
        type: CouponType.flat,
        value: 5000,
        minSpend: 900000,
        expires: soon,
      ),
      Coupon(
        code: 'OLD',
        title: 'Delivered free',
        type: CouponType.freeDelivery,
        value: 0,
        minSpend: 0,
        expires: DateTime(2020),
      ),
    ]);
    if (cart) {
      final dish = demoMenu.firstWhere(
        (m) => m.available && restaurantById(m.restaurantId).open,
      );
      s.addToCart(CartLine(item: dish, qty: 2));
    }
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildSwivtTheme(), home: page),
      ),
    );
    await settle(tester);
    return s;
  }

  testWidgets('checkout: the time and note change from their lines', (
    tester,
  ) async {
    final s = await open(tester, const CheckoutScreen());
    expect(find.text('As soon as possible'), findsOneWidget);
    expect(find.byType(SwCard), findsNWidgets(3));

    await tester.tap(find.text('Note for the rider'));
    await settle(tester);
    await tester.enterText(find.byType(SwField), 'Green gate');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Green gate'), findsOneWidget);
    expect(find.byType(SwField), findsNothing);

    // A time tomorrow, then back to as soon as possible.
    await tester.tap(find.text('As soon as possible'));
    await settle(tester);
    await tester.tap(find.text('Tomorrow'));
    await settle(tester);
    await tester.tap(find.textContaining(RegExp(r'^\d\d:\d\d$')).first);
    await settle(tester);
    await tester.tap(find.textContaining('Schedule for'));
    await settle(tester);
    expect(find.text('As soon as possible'), findsNothing);
    await tester.tap(find.textContaining('Tomorrow,'));
    await settle(tester);
    await tester.tap(find.text('As soon as possible'));
    await settle(tester);
    expect(find.textContaining('Tomorrow,'), findsNothing);
    expect(find.text('As soon as possible'), findsOneWidget);
    await close(tester, s);
  });

  testWidgets('checkout: pickup has no rider note', (tester) async {
    final s = await open(tester, const CheckoutScreen());
    await tester.tap(find.text('Pickup'));
    await settle(tester);
    expect(find.text('Pick up from'), findsOneWidget);
    expect(find.text('Note for the rider'), findsNothing);
    await close(tester, s);
  });

  testWidgets('a ticket is used from Offers once there is a cart', (
    tester,
  ) async {
    final s = await open(tester, const OffersScreen());
    // The ended one isn't offered, and the big one needs more in the cart.
    expect(find.byType(CouponTicket), findsNWidgets(2));
    expect(find.byType(PopFood), findsNothing);
    expect(find.textContaining('more to use'), findsOneWidget);
    await tester.tap(find.text('Use').first);
    await settle(tester);
    expect(s.coupon?.code, 'KARIBU');
    expect(find.text('Applied'), findsOneWidget);
    await close(tester, s);
  });

  testWidgets('with no cart a ticket copies its code', (tester) async {
    final s = await open(tester, const OffersScreen(), cart: false);
    expect(find.text('Copy'), findsNWidgets(2));
    await close(tester, s);
  });

  testWidgets('the promo codes screen shows the same tickets', (tester) async {
    final s = await open(
      tester,
      const CouponsScreen(),
      brightness: Brightness.dark,
    );
    expect(find.byType(CouponTicket), findsNWidgets(3));
    await close(tester, s);
  });

  for (final r in demoRestaurants) {
    testWidgets('${r.name} opens on its banner photo', (tester) async {
      final s = await open(tester, RestaurantScreen(restaurant: r));
      expect(find.byType(ParallaxHero), findsOneWidget);
      expect(find.byType(PopFood), findsNothing);
      expect(find.text(r.name), findsWidgets);
      expect(tester.takeException(), isNull);
      await close(tester, s);
    });
  }

  testWidgets('floating food is on the home cards', (tester) async {
    final s = await open(
      tester,
      const Scaffold(body: SafeArea(child: PromoCarousel())),
    );
    expect(find.text('See menu'), findsWidgets);
    expect(find.byType(PopFood), findsWidgets);
    // Every card carries its restaurant's logo; burgers and pizza come last.
    final seen = <String, String>{};
    for (var i = 0; i < 5; i++) {
      final foods = tester.widgetList<PopFood>(find.byType(PopFood)).toList();
      final logos = tester
          .widgetList<KitchenLogo>(find.byType(KitchenLogo))
          .toList();
      expect(logos, hasLength(foods.length));
      for (final (i, l) in logos.indexed) {
        seen[l.r.name] = foods[i].asset;
      }
      await tester.drag(find.byType(PageView), const Offset(-330, 0));
      await settle(tester);
    }
    expect(seen['Steers'], 'assets/pop/burger.webp');
    expect(seen.values.last, 'assets/pop/pizza_drip.webp');
    await close(tester, s);
  });
}
