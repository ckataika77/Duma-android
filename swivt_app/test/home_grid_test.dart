import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/fake_data.dart';
import 'package:swivt_app/screens/home_feed.dart';
import 'package:swivt_app/widgets/art.dart';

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

  final brands = restaurants.where((r) => r.logo != null).toList();

  test('dishes come only from the given kitchens, without repeats', () {
    final dishes = dishesFrom(brands, count: 7);
    final ids = {for (final r in brands) r.id};
    expect(dishes, hasLength(7));
    expect(dishes.every((m) => ids.contains(m.restaurantId)), isTrue);
    expect({for (final m in dishes) m.id}, hasLength(7));
    expect({for (final m in dishes) foodPhoto(m.kind, m.seed)}, hasLength(7));
    final popular = {for (final m in QuickPicks.picks()) m.id};
    expect(dishes.any((m) => popular.contains(m.id)), isFalse);
  });

  test('no kitchens, or no room, gives no dishes', () {
    expect(dishesFrom([], count: 7), isEmpty);
    expect(dishesFrom(brands, count: 0), isEmpty);
  });
}
