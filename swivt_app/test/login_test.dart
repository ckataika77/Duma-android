import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/store.dart';
import 'package:swivt_app/screens/entry.dart';
import 'package:swivt_app/widgets/ui.dart';

void main() {
  testWidgets('sign in and create account ask for what the API needs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = AppStore();
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    bool enabled(String label) =>
        tester
            .widget<SwButton>(find.widgetWithText(SwButton, label))
            .onPressed !=
        null;
    Finder field(String hint) => find.widgetWithText(TextField, hint);

    expect(enabled('Sign in'), isFalse);
    expect(tester.widget<TextField>(field('Password')).obscureText, isTrue);
    await tester.enterText(field('99 123 4567'), '991234567');
    await tester.enterText(field('Password'), 'short');
    await tester.pump();
    expect(enabled('Sign in'), isTrue);

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pump();
    await tester.enterText(field('Full name'), 'Test Customer');
    await tester.pump();
    expect(
      find.text('Use at least 8 characters, with a letter and a number'),
      findsOneWidget,
    );
    expect(enabled('Create account'), isFalse);
    await tester.enterText(field('Password'), 'secret123');
    await tester.pump();
    expect(enabled('Create account'), isTrue);

    // Stops the store's ticker, which the test would otherwise report.
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
