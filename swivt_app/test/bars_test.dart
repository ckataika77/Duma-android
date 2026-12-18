import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/widgets/ui.dart';

void main() {
  Future<void> phone(WidgetTester tester, Widget body) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 90);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
  }

  Future<Rect> show(WidgetTester tester) async {
    toast(tester.element(find.text('page')), 'Saved');
    await tester.pumpAndSettle();
    return tester.getRect(
      find.ancestor(of: find.text('Saved'), matching: find.byType(Material)),
    );
  }

  testWidgets('a toast sits at the bottom when nothing is pinned there', (
    tester,
  ) async {
    await phone(tester, const Text('page'));
    expect((await show(tester)).bottom, 800 - 16);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('a toast clears what is pinned, and drops when it goes', (
    tester,
  ) async {
    await phone(
      tester,
      const Stack(
        children: [
          Text('page'),
          BottomCta(child: SizedBox(key: Key('cta'), height: 50)),
        ],
      ),
    );
    final above = await show(tester);
    expect(above.bottom, tester.getRect(find.byKey(const Key('cta'))).top - 12);
    // Another screen, with nothing pinned, comes to the front.
    Navigator.of(
      tester.element(find.text('page')),
    ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    final box = find.ancestor(
      of: find.text('Saved'),
      matching: find.byType(Material),
    );
    expect(tester.getRect(box).bottom, 800 - 16);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('content starts below the bar, then scrolls under its glass', (
    tester,
  ) async {
    await phone(
      tester,
      BarPage(
        bar: const TopBar('Checkout'),
        builder: (_, top) => ListView(
          padding: EdgeInsets.only(top: top),
          children: [
            const SizedBox(key: Key('first'), height: 40),
            for (var i = 0; i < 40; i++)
              SizedBox(height: 60, child: Text('$i')),
          ],
        ),
      ),
    );
    final bar = find.byType(FrostBar);
    expect(
      tester.getTopLeft(find.byKey(const Key('first'))).dy,
      tester.getBottomLeft(bar).dy,
    );
    expect(tester.widget<FrostBar>(bar).on, isFalse);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.widget<FrostBar>(bar).on, isTrue);
  });
}
