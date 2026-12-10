import 'dart:math' as math;

/// The words for a spot on the map, as a rider would say them.
class Place {
  const Place(this.line, this.area);

  /// Street or building. Empty when the map knows nothing useful.
  final String line;
  final String area;

  String get summary => line.isEmpty ? area : '$line, $area';
}

/// Reads the `results` of a Google Geocoding reply.
///
/// The first result is often only a plus code, so the street and the area are
/// each looked for across the results. Given the pin ([near], as latitude and
/// longitude), only results close to it count, and the nearest wins: Google
/// also lists roads and areas hundreds of metres away, which named the wrong
/// street for a pin.
Place placeFromGoogle(List<dynamic> results, {(double, double)? near}) {
  List<String> types(Map part) => (part['types'] as List).cast<String>();

  /// Metres from the pin to a result; 0 when either is unknown.
  double away(Map r) {
    final at = (r['geometry'] as Map?)?['location'] as Map?;
    if (near == null || at == null) return 0;
    final (lat, lng) = near;
    final dy = ((at['lat'] as num) - lat) * 111320;
    final dx =
        ((at['lng'] as num) - lng) * 111320 * math.cos(lat * math.pi / 180);
    return math.sqrt(dx * dx + dy * dy);
  }

  // Nearest first; a stable sort keeps Google's order for equal distances.
  final ranked = [
    for (final (i, r) in results.cast<Map>().indexed) (away(r), i, r),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2 - b.$2);

  String? find(List<Map> parts, bool Function(List<String>) matches) {
    for (final part in parts) {
      if (matches(types(part))) return part['long_name'] as String;
    }
    return null;
  }

  /// The first name matching [matches] within [metres] of the pin.
  String? first(double metres, bool Function(List<String>) matches) {
    for (final (distance, _, r) in ranked) {
      if (distance > metres) break;
      final found = find(
        (r['address_components'] as List).cast<Map>(),
        matches,
      );
      if (found != null) return found;
    }
    return null;
  }

  var line = '';
  for (final (distance, _, r) in ranked) {
    // A street further than this isn't the one the pin is on.
    if (distance > 200) break;
    final parts = (r['address_components'] as List).cast<Map>();
    final road = find(parts, (t) => t.contains('route'));
    if (road == null || road == 'Unnamed Road') continue;
    final number = find(parts, (t) => t.contains('street_number'));
    line = number == null ? road : '$number $road';
    break;
  }

  // Neighbourhoods are tagged unevenly, so in this order of preference.
  final area =
      first(
        1500,
        (t) => t.contains('neighborhood') || t.contains('sublocality'),
      ) ??
      // Some neighbourhoods are tagged as nothing but "political".
      first(1500, (t) => t.length == 1 && t.first == 'political') ??
      first(double.infinity, (t) => t.contains('locality')) ??
      'Lilongwe';

  return Place(line, area);
}

/// One autocomplete suggestion. Its location is fetched only when chosen.
class Suggestion {
  const Suggestion(this.id, this.name, this.detail);

  /// Google's place id.
  final String id;
  final String name;

  /// The rest of the address, without the country.
  final String detail;
}

/// Reads the `predictions` of a Places Autocomplete reply.
List<Suggestion> suggestionsFrom(List<dynamic> predictions) => [
  for (final p in predictions)
    Suggestion(
      p['place_id'] as String,
      p['structured_formatting']['main_text'] as String,
      ((p['structured_formatting']['secondary_text'] as String?) ?? '')
          .split(', ')
          .where((part) => part.isNotEmpty && part != 'Malawi')
          .join(', '),
    ),
];
