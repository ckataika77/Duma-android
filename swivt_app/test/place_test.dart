import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/place.dart';

Map<String, dynamic> result(List<(String, List<String>)> parts) => {
  'address_components': [
    for (final (name, types) in parts) {'long_name': name, 'types': types},
  ],
};

const plus = ['plus_code'];
const town = ['locality', 'political'];

void main() {
  test('looks past a plus-code first result for the street and area', () {
    // Trimmed from Google's answer for -15.81085, 35.01393.
    final p = placeFromGoogle([
      result([('52Q7+W99', plus), ('Blantyre', town)]),
      result([
        ('52Q7+XJM', plus),
        ('Kapeni Road', ['route']),
        ('Naperi', ['political']),
        ('Blantyre', town),
      ]),
      result([
        ('Msosa Road', ['route']),
        ('Blantyre', town),
      ]),
    ]);
    expect(p.line, 'Kapeni Road');
    expect(p.area, 'Naperi');
  });

  test('puts the house number with its street', () {
    final p = placeFromGoogle([
      result([
        ('8', ['street_number']),
        ('Kenyatta Drive', ['route']),
        ('Blantyre', town),
      ]),
    ]);
    expect(p.line, '8 Kenyatta Drive');
    expect(p.area, 'Blantyre');
  });

  test('prefers a neighbourhood over the town', () {
    final p = placeFromGoogle([
      result([
        ('Area 47', ['sublocality', 'political']),
        ('Lilongwe', town),
      ]),
    ]);
    expect(p.area, 'Area 47');
  });

  test('skips roads Google has no name for', () {
    final p = placeFromGoogle([
      result([
        ('Unnamed Road', ['route']),
        ('Lilongwe', town),
      ]),
    ]);
    expect(p.line, '');
  });

  test('has something to show when there are no results', () {
    final p = placeFromGoogle([]);
    expect(p.line, '');
    expect(p.area, 'Lilongwe');
  });

  test('summary reads well with or without a street', () {
    expect(const Place('M1 Road', 'Area 47').summary, 'M1 Road, Area 47');
    expect(const Place('', 'Area 47').summary, 'Area 47');
  });
}
