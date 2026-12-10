import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'geocode.dart';
import 'models.dart';

LatLng _latLng(Position p) => LatLng(p.latitude, p.longitude);

/// Asks for location access if needed. False if refused or location is off.
Future<bool> allowLocation() async {
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) {
    p = await Geolocator.requestPermission();
  }
  final granted =
      p == LocationPermission.always || p == LocationPermission.whileInUse;
  return granted && await Geolocator.isLocationServiceEnabled();
}

/// Where the phone last was. Instant, but may be old or missing.
Future<LatLng?> lastPosition() async {
  final p = await Geolocator.getLastKnownPosition();
  return p == null ? null : _latLng(p);
}

/// A fresh fix. Null if none arrives in time, which is common indoors.
Future<LatLng?> freshPosition() async {
  try {
    return _latLng(
      await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      ),
    );
  } catch (_) {
    return null;
  }
}

/// The phone's position as a delivery address, asking for access if needed.
/// Null if location is refused, off, or can't be found.
Future<Address?> addressHere() async {
  if (!await allowLocation()) return null;
  final at = await freshPosition() ?? await lastPosition();
  if (at == null) return null;
  final place = await lookUpPlace(at.latitude, at.longitude);
  return Address(
    id: 'current',
    label: 'Current location',
    line: place.line.isEmpty ? 'Pinned location' : place.line,
    area: place.area,
    at: at,
  );
}
