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

  test('near a pin, takes the nearest road and skips far ones', () {
    Map<String, dynamic> at(
      double lat,
      double lng,
      List<(String, List<String>)> parts,
    ) => {
      ...result(parts),
      'geometry': {
        'location': {'lat': lat, 'lng': lng},
      },
    };
    // Lilongwe, -13.9833, 33.7833: the only named road is 360 m away and the
    // area 780 m away.
    final far = placeFromGoogle(
      [
        at(-13.9833, 33.7833, [('2Q8M+M8', plus), ('Lilongwe', town)]),
        at(-13.9851, 33.7850, [('2Q7J+XWW', plus), ('Lilongwe', town)]),
        at(-13.9830, 33.7800, [
          ('Mzimba', ['route']),
          ('Lilongwe', town),
        ]),
        at(-13.9800, 33.7880, [
          ('Area 33', ['neighborhood', 'political']),
          ('Lilongwe', town),
        ]),
      ],
      near: (-13.9833, 33.7833),
    );
    expect(far.line, '');
    expect(far.area, 'Area 33');

    // Blantyre: a road 41 m away beats one on a building 92 m away.
    final near = placeFromGoogle(
      [
        at(-15.81163, 35.01375, [
          ('52Q7+XJM', plus),
          ('Kapeni Road', ['route']),
          ('Naperi', ['political', 'sublocality']),
          ('Blantyre', town),
        ]),
        at(-15.81050, 35.01390, [
          ('Msosa Road', ['route']),
          ('Blantyre', town),
        ]),
      ],
      near: (-15.81085, 35.01393),
    );
    expect(near.line, 'Msosa Road');
    expect(near.area, 'Naperi');
  });
}
