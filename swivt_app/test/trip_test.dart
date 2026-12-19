import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:swivt_app/data/place.dart';
import 'package:swivt_app/data/trip.dart';

void main() {
  test('decodes Google polylines', () {
    // Google's own documented example.
    final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(points.length, 3);
    expect(points[0].latitude, closeTo(38.5, 1e-5));
    expect(points[0].longitude, closeTo(-120.2, 1e-5));
    expect(points[2].latitude, closeTo(43.252, 1e-5));
    expect(points[2].longitude, closeTo(-126.453, 1e-5));
  });

  test('uses the City Centre kitchen for a Lilongwe address', () {
    const areaFortySeven = LatLng(-13.9588, 33.7548);
    expect(tripFor(areaFortySeven).kitchen, kitchenPin);
  });

  test('uses the real kitchen when the restaurant has a location', () {
    const areaFortySeven = LatLng(-13.9588, 33.7548);
    const areaThree = LatLng(-13.9833, 33.7741);
    final t = tripFor(areaFortySeven, areaThree);
    expect(t.kitchen, areaThree);
    expect(t.home, areaFortySeven);
  });

  test('puts the kitchen near an address in another city', () {
    const blantyre = LatLng(-15.8108, 35.0139);
    final t = tripFor(blantyre);
    expect(distanceKm(t.kitchen, blantyre), inInclusiveRange(1, 5));
    expect(distanceKm(t.riderStart, t.kitchen), inInclusiveRange(0.3, 3));
  });

  test('a straight line runs end to end', () {
    const a = LatLng(0, 0), b = LatLng(1, 2);
    final line = straightLine(a, b);
    expect(line.first, a);
    expect(line.last, b);
  });

  test('takes the shortest of the routes Google offers', () {
    Map<String, dynamic> route(String line, List<int> legs) => {
      'overview_polyline': {'points': line},
      'legs': [
        for (final m in legs)
          {
            'distance': {'value': m},
            'duration': {'value': m ~/ 5},
          },
      ],
    };
    final r = shortestRoute([
      route('long', [4800]),
      route('short', [1000, 2000]),
      route('middle', [3500]),
    ]);
    expect(r!.line, 'short');
    expect(r.km, 3.0);
    expect(r.minutes, 10);
    expect(shortestRoute(const []), isNull);
  });

  test('says how far and how long, rounded for people', () {
    expect(tripLabel(0.4, 1), '400 m · 1 min');
    expect(tripLabel(3.04, 7.6), '3.0 km · 8 min');
    expect(tripLabel(12.6, 25), '13 km · 25 min');
  });

  test('reads autocomplete suggestions', () {
    final s = suggestionsFrom([
      {
        'place_id': 'abc',
        'structured_formatting': {
          'main_text': 'Chichiri Shopping Mall',
          'secondary_text': 'Kamuzu Highway, Blantyre, Malawi',
        },
      },
      {
        'place_id': 'def',
        'structured_formatting': {'main_text': 'Blantyre'},
      },
    ]);
    expect(s[0].id, 'abc');
    expect(s[0].name, 'Chichiri Shopping Mall');
    expect(s[0].detail, 'Kamuzu Highway, Blantyre');
    expect(s[1].detail, '');
  });

  test('map markers follow the screen, within limits', () {
    final phone = markerSizes(411); // a typical phone, in logical pixels
    expect(phone.rider, closeTo(23.8, 0.1));
    expect(phone.pin, closeTo(21.4, 0.1));
    expect(markerSizes(300).rider, 20); // small phones keep a usable size
    expect(markerSizes(900).rider, 30); // tablets don't get huge markers
    expect(markerSizes(900).pin, 26);
  });
}
