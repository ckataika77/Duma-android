import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/models.dart';
import 'package:swivt_app/data/store.dart';
import 'package:swivt_app/screens/entry.dart';

void main() {
  test('a new phone starts with nothing made up', () {
    final s = AppStore();
    addTearDown(s.dispose);
    expect((s.signedIn, s.name, s.phone, s.email), (false, '', '', ''));
    expect(s.orders, isEmpty);
    expect(s.notifications, isEmpty);
    expect(s.addresses, isEmpty);
    expect(s.payMethods, isEmpty);
    expect(s.coupons, isEmpty);
    expect((s.wallet, s.points), (0, 0));
  });

  test('an address survives being saved', () {
    const a = Address(id: '1', label: 'Home', line: 'Road', area: 'Area 3');
    expect(Address.fromJson(a.toJson()).full, 'Road, Area 3');
  });

  testWidgets('a favourite asks for sign-in, then is saved', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = AppStore();
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => tapFavourite(c, 'r6'),
              child: const Text('heart'),
            ),
          ),
        ),
      ),
    );

    // Backing out saves nothing.
    await tester.tap(find.text('heart'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    Navigator.pop(tester.element(find.byType(LoginScreen)));
    await tester.pumpAndSettle();
    expect(store.favourites, isEmpty);

    await tester.tap(find.text('heart'));
    await tester.pumpAndSettle();
    store.signedIn = true;
    Navigator.pop(tester.element(find.byType(LoginScreen)), true);
    await tester.pumpAndSettle();
    expect(store.isFavourite('r6'), isTrue);

    await tester.tap(find.text('heart'));
    await tester.pumpAndSettle();
    expect(store.isFavourite('r6'), isFalse);

    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
