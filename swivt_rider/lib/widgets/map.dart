import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/routes.dart';
import '../theme/theme.dart';

/// A real map of the demo trip in Lilongwe.
///
/// Tiles are OpenStreetMap's standard tiles (free, no key), recoloured to
/// sit in the theme: muted in light mode, a warm dark grey in dark mode.
/// flutter_map keeps the tiles it has shown in its built-in cache, so a map
/// seen once still draws offline.
///
/// OSM's tile servers are for light use only. Before launch, point
/// [_tileUrl] at a provider with a free tier and a key (MapTiler, Stadia) or
/// at our own tiles, and keep the attribution.
///
/// [progress] runs 0 to 1 along the current leg and places the rider dot;
/// while [pickupLeg] the lit route is the ride to the kitchen, otherwise the
/// ride to the customer. [pinOnly] shows just the delivery address.
class MapArt extends StatelessWidget {
  const MapArt({
    super.key,
    this.progress,
    this.height,
    this.pinOnly = false,
    this.pickupLeg = false,
  });

  final double? progress;
  final double? height;
  final bool pinOnly;
  final bool pickupLeg;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress ?? 0),
        duration: const Duration(milliseconds: 950),
        builder: (context, p, _) => _SwMap(
          progress: progress == null ? null : p,
          pinOnly: pinOnly,
          pickupLeg: pickupLeg,
        ),
      ),
    );
  }
}

class _SwMap extends StatelessWidget {
  const _SwMap({
    required this.progress,
    required this.pinOnly,
    required this.pickupLeg,
  });

  final double? progress;
  final bool pinOnly;
  final bool pickupLeg;

  static const _attribution = '© OpenStreetMap contributors';
  static const _tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  // Grey, inverted and warmed, so land is dark, roads darker and labels
  // light, close to the app's canvas.
  static const _darkTiles = ColorFilter.matrix([
    -0.159, -0.536, -0.054, 0, 208, //
    -0.159, -0.536, -0.054, 0, 206, //
    -0.159, -0.536, -0.054, 0, 201, //
    0, 0, 0, 1, 0,
  ]);

  // OSM's own colours at 45% saturation, so the route stays the loudest line.
  static const _lightTiles = ColorFilter.matrix([
    0.567, 0.393, 0.040, 0, 0, //
    0.117, 0.843, 0.040, 0, 0, //
    0.117, 0.393, 0.490, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = Sw.isDark;
    final style = dark ? 'dark' : 'light';
    final leg = pickupLeg ? pickupRoute : dropRoute;
    final rider = progress == null ? null : _along(leg, progress!);
    final fit = pinOnly
        ? null
        : CameraFit.coordinates(
            coordinates: pickupLeg ? [...pickupRoute, homePin] : dropRoute,
            padding: const EdgeInsets.fromLTRB(36, 96, 36, 64),
          );

    return FlutterMap(
      // A new key per theme, so the tiles swap style when the theme flips.
      key: ValueKey(style),
      options: MapOptions(
        initialCenter: homePin,
        initialZoom: 15,
        initialCameraFit: fit,
        backgroundColor: Sw.bg,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.none,
        ),
      ),
      children: [
        ColorFiltered(
          colorFilter: dark ? _darkTiles : _lightTiles,
          child: TileLayer(
            urlTemplate: _tileUrl,
            userAgentPackageName: 'com.swivt.swivt_rider',
          ),
        ),
        if (!pinOnly)
          PolylineLayer(
            polylines: [
              // The leg not being ridden waits, unlit.
              Polyline(
                points: pickupLeg ? dropRoute : pickupRoute,
                strokeWidth: 4,
                color: Sw.text3.withValues(alpha: 0.6),
              ),
              Polyline(
                points: leg,
                strokeWidth: 5,
                color: Sw.accent,
                borderStrokeWidth: 2,
                borderColor: Sw.bg.withValues(alpha: 0.5),
              ),
              if (progress != null && progress! > 0)
                Polyline(
                  points: _upTo(leg, progress!),
                  strokeWidth: 5,
                  color: Sw.text3,
                ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (!pinOnly)
              Marker(
                point: kitchenPin,
                width: 34,
                height: 34,
                child: const _Pin(Icons.storefront_rounded),
              ),
            Marker(
              point: homePin,
              width: 34,
              height: 34,
              child: const _Pin(Icons.home_rounded, lit: true),
            ),
            if (rider != null)
              Marker(
                point: rider,
                width: 22,
                height: 22,
                child: const _RiderDot(),
              ),
          ],
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 8, 4),
            child: Text(
              _attribution,
              style: T.meta.copyWith(fontSize: 9, color: Sw.text3),
            ),
          ),
        ),
      ],
    );
  }
}

double _dist(LatLng a, LatLng b) {
  final dx = (a.longitude - b.longitude) * math.cos(a.latitudeInRad);
  final dy = a.latitude - b.latitude;
  return math.sqrt(dx * dx + dy * dy);
}

/// The point [t] of the way along [line], by distance.
LatLng _along(List<LatLng> line, double t) {
  final total = [
    for (var i = 1; i < line.length; i++) _dist(line[i - 1], line[i]),
  ].fold<double>(0, (a, b) => a + b);
  var left = total * t.clamp(0.0, 1.0);
  for (var i = 1; i < line.length; i++) {
    final d = _dist(line[i - 1], line[i]);
    if (left <= d && d > 0) {
      final f = left / d;
      final a = line[i - 1], b = line[i];
      return LatLng(
        a.latitude + (b.latitude - a.latitude) * f,
        a.longitude + (b.longitude - a.longitude) * f,
      );
    }
    left -= d;
  }
  return line.last;
}

/// The part of [line] already ridden at [t].
List<LatLng> _upTo(List<LatLng> line, double t) {
  final end = _along(line, t);
  final total = [
    for (var i = 1; i < line.length; i++) _dist(line[i - 1], line[i]),
  ].fold<double>(0, (a, b) => a + b);
  var left = total * t.clamp(0.0, 1.0);
  final out = [line.first];
  for (var i = 1; i < line.length; i++) {
    final d = _dist(line[i - 1], line[i]);
    if (left <= d) break;
    out.add(line[i]);
    left -= d;
  }
  return out..add(end);
}

class _Pin extends StatelessWidget {
  const _Pin(this.icon, {this.lit = false});
  final IconData icon;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: lit ? Sw.accent : Sw.surface1,
        shape: BoxShape.circle,
        border: Border.all(color: lit ? Sw.onAccent : Sw.lineStrong, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, size: 17, color: lit ? Sw.onAccent : Sw.text),
    );
  }
}

class _RiderDot extends StatelessWidget {
  const _RiderDot();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Sw.text,
        shape: BoxShape.circle,
        border: Border.all(color: Sw.accent, width: 4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
