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
/// each taken from the first result that has one. Results come nearest first.
Place placeFromGoogle(List<dynamic> results) {
  List<String> types(Map part) => (part['types'] as List).cast<String>();
  final addresses = [
    for (final r in results) (r['address_components'] as List).cast<Map>(),
  ];

  String? find(List<Map> parts, bool Function(List<String>) matches) {
    for (final part in parts) {
      if (matches(types(part))) return part['long_name'] as String;
    }
    return null;
  }

  String? first(bool Function(List<String>) matches) {
    for (final parts in addresses) {
      final found = find(parts, matches);
      if (found != null) return found;
    }
    return null;
  }

  var line = '';
  for (final parts in addresses) {
    final road = find(parts, (t) => t.contains('route'));
    if (road == null || road == 'Unnamed Road') continue;
    final number = find(parts, (t) => t.contains('street_number'));
    line = number == null ? road : '$number $road';
    break;
  }

  final area =
      first((t) => t.contains('neighborhood') || t.contains('sublocality')) ??
      // Some neighbourhoods are tagged as nothing but "political".
      first((t) => t.length == 1 && t.first == 'political') ??
      first((t) => t.contains('locality')) ??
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
