import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_rider/widgets/ui.dart';

void main() {
  testWidgets('the logo is DumaBuy’s', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: SwLogo())));
    final logo = tester.widget<Image>(find.byType(Image));
    expect(logo.semanticLabel, 'DumaBuy');
    expect((logo.image as AssetImage).assetName, contains('dumabuy'));
  });
}
