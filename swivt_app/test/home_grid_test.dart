import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/fake_data.dart';

void main() {
  test('only known brands are bundled, each with dishes', () {
    expect(
      {for (final r in demoRestaurants) r.name},
      {'KFC', 'Steers', 'Starbucks', 'Kips', 'Amaryllis Hotel'},
    );
    expect(demoRestaurants.every((r) => r.logo != null), isTrue);
    expect(
      {for (final m in demoMenu) m.restaurantId},
      {for (final r in demoRestaurants) r.id},
    );
  });
}
