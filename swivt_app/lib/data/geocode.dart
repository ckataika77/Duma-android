import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'place.dart';
import 'trip.dart';

// The key is set at build time and held by the native side.
const _config = MethodChannel('swivt/config');
String? _key;

/// Calls a Google Maps web service and returns its JSON.
Future<Map<String, dynamic>> _google(
  String path,
  Map<String, String> query,
) async {
  _key ??= await _config.invokeMethod<String>('mapsApiKey');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final uri = Uri.https('maps.googleapis.com', path, {
      ...query,
      'language': 'en',
      'key': _key ?? '',
    });
    final response = await (await client.getUrl(
      uri,
    )).close().timeout(const Duration(seconds: 8));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    return jsonDecode(body) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

/// Asks Google what is at this spot. If that fails, returns a [Place] with no
/// street, for the user to type.
Future<Place> lookUpPlace(double latitude, double longitude) async {
  try {
    final reply = await _google('/maps/api/geocode/json', {
      'latlng': '$latitude,$longitude',
    });
    return placeFromGoogle(
      reply['results'] as List,
      near: (latitude, longitude),
    );
  } catch (_) {
    return placeFromGoogle(const []);
  }
}

/// Suggestions for half-typed [text], in Malawi, nearest to [near] first.
/// Empty if nothing matches or the phone is offline.
///
/// Pass the same [session] to this and to [placeLocation] for one search, so
/// Google bills the typing and the final pick as one session.
Future<List<Suggestion>> suggestPlaces(
  String text, {
  required String session,
  LatLng? near,
}) async {
  try {
    final reply = await _google('/maps/api/place/autocomplete/json', {
      'input': text,
      'components': 'country:mw',
      'sessiontoken': session,
      if (near != null) ...{
        'location': '${near.latitude},${near.longitude}',
        'radius': '50000',
      },
    });
    return suggestionsFrom(reply['predictions'] as List);
  } catch (_) {
    return const [];
  }
}

/// Where a chosen suggestion is. Null if it can't be fetched.
Future<LatLng?> placeLocation(String id, {required String session}) async {
  try {
    final reply = await _google('/maps/api/place/details/json', {
      'place_id': id,
      'fields': 'geometry',
      'sessiontoken': session,
    });
    final at = reply['result']['geometry']['location'];
    return LatLng((at['lat'] as num).toDouble(), (at['lng'] as num).toDouble());
  } catch (_) {
    return null;
  }
}

/// A route along the roads.
class Road {
  const Road(this.points, {this.estimate = false, this.km, this.minutes});
  final List<LatLng> points;

  /// Length and riding time, when Google measured them.
  final double? km;
  final double? minutes;

  /// True when this is a straight line because no route could be fetched.
  final bool estimate;
}

final _roads = <String, Road>{};

/// The shortest road route from [a] to [b].
/// Kept for the session, so a trip is fetched once.
Future<Road> roadBetween(LatLng a, LatLng b) async {
  final id = '${a.latitude},${a.longitude}|${b.latitude},${b.longitude}';
  final known = _roads[id];
  if (known != null) return known;
  try {
    final reply = await _google('/maps/api/directions/json', {
      'origin': '${a.latitude},${a.longitude}',
      'destination': '${b.latitude},${b.longitude}',
      'mode': 'driving',
      'alternatives': 'true',
    });
    final best = shortestRoute(reply['routes'] as List);
    if (best == null) throw StateError('No route');
    return _roads[id] = Road(
      decodePolyline(best.line),
      km: best.km,
      minutes: best.minutes,
    );
  } catch (e) {
    debugPrint('Directions failed, drawing a straight line: $e');
    // Not cached, so the next look tries the roads again.
    return Road(straightLine(a, b), estimate: true);
  }
}
