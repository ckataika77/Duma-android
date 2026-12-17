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

/// Fetches JSON from a free OpenStreetMap service. Their rules ask for an
/// app name in the User-Agent and at most a request a second, so calls are
/// spaced out here.
Future<Map<String, dynamic>> _osm(Uri uri) async {
  final wait = _osmLast
      .add(const Duration(milliseconds: 1100))
      .difference(DateTime.now());
  if (wait > Duration.zero) await Future<void>.delayed(wait);
  _osmLast = DateTime.now();
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'DumaBuy-customer-app/1.0';
  try {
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

DateTime _osmLast = DateTime(2000);

/// What is at this spot. Google first; when Google refuses (the project's
/// billing is off, for one) or names nothing nearer than the city,
/// OpenStreetMap. Failing both, a [Place] with no street.
Future<Place> lookUpPlace(double latitude, double longitude) async {
  final fallback = placeFromGoogle(const []);
  try {
    final reply = await _google('/maps/api/geocode/json', {
      'latlng': '$latitude,$longitude',
    });
    if (reply['status'] == 'OK') {
      final p = placeFromGoogle(
        reply['results'] as List,
        near: (latitude, longitude),
      );
      if (p.line.isNotEmpty || p.area != fallback.area) return p;
    } else {
      debugPrint(
        'Google geocoding: ${reply['status']} ${reply['error_message'] ?? ''}',
      );
    }
  } catch (e) {
    debugPrint('Google geocoding failed: $e');
  }
  try {
    final reply = await _osm(
      Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': '$latitude',
        'lon': '$longitude',
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'en',
      }),
    );
    final p = placeFromOsm(reply);
    if (p != null) return p;
  } catch (e) {
    debugPrint('OpenStreetMap lookup failed: $e');
  }
  return fallback;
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
    if (reply['status'] == 'OK') {
      return suggestionsFrom(reply['predictions'] as List);
    }
  } catch (_) {}
  // Google refused or found nothing: OpenStreetMap's Photon, kept to Malawi.
  try {
    final reply = await _osm(
      Uri.https('photon.komoot.io', '/api/', {
        'q': text,
        'limit': '8',
        'lang': 'en',
        'bbox': '32.67,-17.13,35.92,-9.37',
        if (near != null) ...{
          'lat': '${near.latitude}',
          'lon': '${near.longitude}',
        },
      }),
    );
    return suggestionsFromPhoton(reply);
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

/// The shortest of OSRM's driving routes from [a] to [b], or null.
Future<Road?> _osrmRoute(LatLng a, LatLng b) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}',
      {'alternatives': 'true', 'overview': 'full', 'geometries': 'polyline'},
    );
    final response = await (await client.getUrl(
      uri,
    )).close().timeout(const Duration(seconds: 8));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    final reply = jsonDecode(body) as Map<String, dynamic>;
    if (reply['code'] != 'Ok') return null;
    Map<String, dynamic>? best;
    for (final r in (reply['routes'] as List).cast<Map<String, dynamic>>()) {
      if (best == null || (r['distance'] as num) < (best['distance'] as num)) {
        best = r;
      }
    }
    if (best == null) return null;
    return Road(
      decodePolyline(best['geometry'] as String),
      km: (best['distance'] as num) / 1000,
      minutes: (best['duration'] as num) / 60,
    );
  } finally {
    client.close(force: true);
  }
}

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
    final best = reply['status'] == 'OK'
        ? shortestRoute(reply['routes'] as List)
        : null;
    if (best != null) {
      return _roads[id] = Road(
        decodePolyline(best.line),
        km: best.km,
        minutes: best.minutes,
      );
    }
    debugPrint(
      'Google directions: ${reply['status']} ${reply['error_message'] ?? ''}',
    );
  } catch (e) {
    debugPrint('Google directions failed: $e');
  }
  // Google refuses routes until billing is on for the Maps project; the
  // OpenStreetMap router still gives real roads.
  try {
    final osm = await _osrmRoute(a, b);
    if (osm != null) return _roads[id] = osm;
  } catch (e) {
    debugPrint('OSRM failed, drawing a straight line: $e');
  }
  // Not cached, so the next look tries the roads again.
  return Road(straightLine(a, b), estimate: true);
}
