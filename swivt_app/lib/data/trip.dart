import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The demo address, Area 47, used before the user has one of their own.
const homePin = LatLng(-13.95846, 33.75568);

/// The demo kitchen, City Centre, Lilongwe.
const kitchenPin = LatLng(-13.96347, 33.79247);

/// The three points of a delivery: where the rider sets off, the kitchen, and
/// the door.
class Trip {
  const Trip(this.riderStart, this.kitchen, this.home);
  final LatLng riderStart;
  final LatLng kitchen;
  final LatLng home;
}

/// The trip from the restaurant at [from] to [home].
///
/// Bundled restaurants have no location. Theirs is the City Centre kitchen
/// when the address is in Lilongwe and otherwise a short ride from the door.
/// The rider's start is made up until the API sends real rider positions.
Trip tripFor(LatLng home, [LatLng? from]) {
  final kitchen =
      from ??
      (distanceKm(home, kitchenPin) < 25
          ? kitchenPin
          : LatLng(home.latitude - 0.012, home.longitude + 0.018));
  final riderStart = LatLng(
    kitchen.latitude - 0.004,
    kitchen.longitude + 0.006,
  );
  return Trip(riderStart, kitchen, home);
}

double _rad(double deg) => deg * math.pi / 180;

/// Great-circle distance.
double distanceKm(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLng = _rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.latitude)) *
          math.cos(_rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 6371 * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
}

/// What to draw when no road route can be fetched.
List<LatLng> straightLine(LatLng a, LatLng b, {int steps = 20}) => [
  for (var i = 0; i <= steps; i++)
    i == steps
        ? b
        : LatLng(
            a.latitude + (b.latitude - a.latitude) * i / steps,
            a.longitude + (b.longitude - a.longitude) * i / steps,
          ),
];

/// Google's encoded polyline format.
List<LatLng> decodePolyline(String encoded) {
  final points = <LatLng>[];
  var index = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, result = 0, b = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += next();
    lng += next();
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// The shortest of Google's routes, by distance. Riders on motorbikes care
/// about kilometres more than Google's idea of fastest.
({String line, double km, double minutes})? shortestRoute(
  List<dynamic> routes,
) {
  ({String line, double km, double minutes})? best;
  for (final r in routes) {
    num total(String key) => (r['legs'] as List).fold<num>(
      0,
      (sum, leg) => sum + (leg[key]['value'] as num),
    );
    final km = total('distance') / 1000;
    if (best == null || km < best.km) {
      best = (
        line: r['overview_polyline']['points'] as String,
        km: km.toDouble(),
        minutes: total('duration') / 60,
      );
    }
  }
  return best;
}

/// "3.0 km · 8 min", the way the trip is shown on the map.
String tripLabel(double km, double minutes) {
  final distance = km < 1
      ? '${(km * 100).round() * 10} m'
      : km < 10
      ? '${km.toStringAsFixed(1)} km'
      : '${km.round()} km';
  return '$distance · ${math.max(1, minutes.round())} min';
}

/// Map marker sizes for a screen whose shorter side is [shortestSide]
/// logical pixels: about 6% of it for the rider, a little less for pins,
/// kept between a size a thumb can find and one that hides the streets.
({double pin, double rider}) markerSizes(double shortestSide) => (
  pin: (shortestSide * 0.052).clamp(18.0, 26.0),
  rider: (shortestSide * 0.058).clamp(20.0, 30.0),
);
