import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../data/geocode.dart';
import '../data/store.dart';
import '../data/trip.dart';
import '../theme/theme.dart';

/// A live Google map of a delivery: the rider's ride to the kitchen, then on
/// to [home] along real roads.
///
/// [home] defaults to the selected delivery address. [progress] runs 0 to 1
/// along the current leg and places the rider's bike; while [pickupLeg] the
/// lit route is the ride to the kitchen, otherwise the ride to the customer.
/// [pinOnly] shows just the address. With [interactive] on, the map pans,
/// zooms and rotates, and a button frames the trip again.
/// The closest the trip map frames itself: a few streets around the route.
const _maxFitZoom = 15.5;

class MapArt extends StatelessWidget {
  const MapArt({
    super.key,
    this.progress,
    this.height,
    this.home,
    this.kitchen,
    this.pinOnly = false,
    this.pickupLeg = false,
    this.interactive = true,
    this.topInset = 60,
    this.bottomInset = 0,
  });

  final double? progress;
  final double? height;
  final LatLng? home;

  /// Where the restaurant is; null when that isn't known.
  final LatLng? kitchen;
  final bool pinOnly;
  final bool pickupLeg;
  final bool interactive;

  /// Room kept clear for what floats over the top and bottom of the map, so
  /// the trip is framed in the part that shows and the controls sit above a
  /// sheet.
  final double topInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final home = this.home ?? context.store.address?.at ?? homePin;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress ?? 0),
        // The store moves the rider once a second; a slide of exactly that
        // long keeps the bike moving without a pause between steps.
        duration: const Duration(seconds: 1),
        builder: (context, p, _) => _SwMap(
          trip: tripFor(home, kitchen),
          progress: progress == null ? null : p,
          pinOnly: pinOnly,
          pickupLeg: pickupLeg,
          interactive: interactive,
          topInset: topInset,
          bottomInset: bottomInset,
        ),
      ),
    );
  }
}

class _SwMap extends StatefulWidget {
  const _SwMap({
    required this.trip,
    required this.progress,
    required this.pinOnly,
    required this.pickupLeg,
    required this.interactive,
    required this.topInset,
    required this.bottomInset,
  });

  final Trip trip;
  final double? progress;
  final bool pinOnly;
  final bool pickupLeg;
  final bool interactive;
  final double topInset;
  final double bottomInset;

  @override
  State<_SwMap> createState() => _SwMapState();
}

class _SwMapState extends State<_SwMap> with SingleTickerProviderStateMixin {
  /// Fills the route with orange from end to end, then starts again, while
  /// the order waits for its rider. SkyERide's ride preview does the same.
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  );

  GoogleMapController? _controller;
  _Icons? _icons;

  /// The theme and size the current icons were drawn for.
  (bool, double)? _iconsFor;

  /// The two legs, straight lines until the roads arrive.
  late Road _toKitchen;
  late Road _toHome;

  /// Set once the user moves the map; until then it keeps the trip framed.
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _route();
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// The reveal runs only while nothing is moving yet, and not for people who
  /// asked for less motion.
  void _syncReveal() {
    final run =
        !widget.pinOnly &&
        (widget.progress ?? 0) == 0 &&
        widget.interactive &&
        !MediaQuery.disableAnimationsOf(context);
    if (run && !_reveal.isAnimating) {
      _reveal.repeat();
    } else if (!run && _reveal.isAnimating) {
      _reveal.stop();
      _reveal.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIcons();
  }

  @override
  void didUpdateWidget(_SwMap old) {
    super.didUpdateWidget(old);
    _loadIcons();
    if (old.trip.home != widget.trip.home ||
        old.trip.kitchen != widget.trip.kitchen) {
      _touched = false;
      _route();
    } else if (old.pickupLeg != widget.pickupLeg ||
        old.pinOnly != widget.pinOnly) {
      _fit();
    }
  }

  /// Draws straight lines at once, then swaps in the roads.
  Future<void> _route() async {
    final t = widget.trip;
    _toKitchen = Road(straightLine(t.riderStart, t.kitchen), estimate: true);
    _toHome = Road(straightLine(t.kitchen, t.home), estimate: true);
    if (widget.pinOnly) return;
    final roads = await Future.wait([
      roadBetween(t.riderStart, t.kitchen),
      roadBetween(t.kitchen, t.home),
    ]);
    if (!mounted ||
        widget.trip.home != t.home ||
        widget.trip.kitchen != t.kitchen) {
      return;
    }
    setState(() {
      _toKitchen = roads[0];
      _toHome = roads[1];
    });
    if (!_touched) _fit();
  }

  /// Markers are bitmaps, so they are redrawn when the theme flips.
  Future<void> _loadIcons() async {
    final sizes = markerSizes(MediaQuery.sizeOf(context).shortestSide);
    final key = (Sw.isDark, sizes.rider);
    if (_iconsFor == key) return;
    _iconsFor = key;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final icons = _Icons(
      kitchen: await _pinBitmap(Icons.storefront_rounded, sizes.pin, ratio),
      home: await _pinBitmap(Icons.home_rounded, sizes.pin, ratio, lit: true),
      riderEast: await _riderBitmap(sizes.rider, ratio),
      riderWest: await _riderBitmap(sizes.rider, ratio, west: true),
    );
    if (mounted) setState(() => _icons = icons);
  }

  /// Frames the whole trip, or the address alone.
  Future<void> _fit({bool animate = false}) async {
    final controller = _controller;
    if (controller == null) return;
    final CameraUpdate update;
    if (widget.pinOnly) {
      update = CameraUpdate.newLatLngZoom(widget.trip.home, 15);
    } else {
      final points = widget.pickupLeg
          ? [..._toKitchen.points, widget.trip.home]
          : _toHome.points;
      final lats = points.map((p) => p.latitude);
      final lngs = points.map((p) => p.longitude);
      update = CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(lats.reduce(math.min), lngs.reduce(math.min)),
          northeast: LatLng(lats.reduce(math.max), lngs.reduce(math.max)),
        ),
        64,
      );
    }
    animate
        ? await controller.animateCamera(update)
        : await controller.moveCamera(update);
    // A short trip would otherwise fill the screen with a few houses.
    if (!widget.pinOnly && await controller.getZoomLevel() > _maxFitZoom) {
      await controller.moveCamera(CameraUpdate.zoomTo(_maxFitZoom));
    }
  }

  Polyline _line(String id, Road road, Color color, int width, int z) {
    return Polyline(
      polylineId: PolylineId(id),
      points: road.points,
      width: width,
      color: color,
      zIndex: z,
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      jointType: JointType.round,
      // A straight line is a guess, not a road, so it says so.
      patterns: road.estimate
          ? [PatternItem.dash(18), PatternItem.gap(10)]
          : const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Not from build itself: stopping resets the value, which rebuilds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncReveal();
    });
    return AnimatedBuilder(
      animation: _reveal,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final progress = widget.progress;
    final pinOnly = widget.pinOnly;
    final trip = widget.trip;
    final leg = widget.pickupLeg ? _toKitchen : _toHome;
    final line = leg.points;
    final rider = progress == null ? null : _along(line, progress);
    // The bike faces the way it's going, judged a little way down the road.
    final west =
        progress != null &&
        _along(line, math.min(progress + 0.03, 1)).longitude <
            _along(line, math.max(math.min(progress, 0.97), 0)).longitude;
    final icons = _icons;
    final interactive = widget.interactive;

    final map = GoogleMap(
      initialCameraPosition: CameraPosition(target: trip.home, zoom: 15),
      onMapCreated: (controller) {
        _controller = controller;
        // The map needs a size before it can fit bounds.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fit();
        });
      },
      style: swMapStyle,
      // Room for the controls that float over the top of the map.
      padding: pinOnly
          ? EdgeInsets.zero
          : EdgeInsets.only(top: widget.topInset, bottom: widget.bottomInset),
      // The map takes every drag it gets, rather than the page scrolling.
      gestureRecognizers: interactive
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      compassEnabled: interactive,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      rotateGesturesEnabled: interactive,
      scrollGesturesEnabled: interactive,
      tiltGesturesEnabled: interactive,
      zoomGesturesEnabled: interactive,
      polylines: {
        if (!pinOnly) ...[
          // The leg not being ridden waits, unlit. Without a rider there is
          // only the way from the kitchen to the door.
          if (progress != null)
            _line(
              'waiting',
              widget.pickupLeg ? _toHome : _toKitchen,
              Sw.text3.withValues(alpha: 0.6),
              4,
              0,
            ),
          // While the reveal runs, the road is grey and the fill is orange.
          _line(
            'leg',
            leg,
            _reveal.isAnimating ? Sw.text3.withValues(alpha: 0.7) : Sw.accent,
            5,
            1,
          ),
          // 0 to 0.8 of each loop fills the line; the rest holds it full.
          if (_reveal.isAnimating && _reveal.value > 0.02)
            _line(
              'reveal',
              Road(
                _upTo(line, _step(math.min(_reveal.value / 0.8, 1))),
                estimate: leg.estimate,
              ),
              Sw.accent,
              5,
              2,
            ),
          if (progress != null && progress > 0)
            _line(
              'ridden',
              Road(_upTo(line, _step(progress)), estimate: leg.estimate),
              Sw.text3,
              5,
              2,
            ),
        ],
      },
      markers: {
        if (icons != null) ...[
          if (!pinOnly) _marker('kitchen', _toHome.points.first, icons.kitchen),
          _marker('home', trip.home, icons.home, z: 1),
          if (rider != null)
            _marker(
              'rider',
              rider,
              west ? icons.riderWest : icons.riderEast,
              z: 2,
            ),
        ],
      },
    );

    final label = _distanceLeft(leg, progress);
    final chip = label == null || pinOnly
        ? null
        : Positioned(
            left: 12,
            bottom: 12 + widget.bottomInset,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Sw.surface1,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Sw.line),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 8),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.route_rounded, size: 16, color: Sw.accent),
                  const SizedBox(width: 6),
                  Text(label, style: T.meta.medium.tint(Sw.text)),
                ],
              ),
            ),
          );

    if (!interactive) return map;
    return Stack(
      children: [
        Listener(onPointerDown: (_) => _touched = true, child: map),
        ?chip,
        Positioned(
          right: 12,
          bottom: 12 + widget.bottomInset,
          child: Material(
            color: Sw.surface1,
            shape: CircleBorder(side: BorderSide(color: Sw.line)),
            elevation: 3,
            child: IconButton(
              tooltip: pinOnly ? 'Back to the address' : 'Show the whole trip',
              icon: Icon(
                pinOnly ? Icons.home_rounded : Icons.zoom_out_map_rounded,
                color: Sw.text,
                size: 20,
              ),
              onPressed: () {
                _touched = false;
                _fit(animate: true);
              },
            ),
          ),
        ),
      ],
    );
  }

  /// What is left of the leg being ridden, as "2.1 km · 6 min". Null until
  /// Google has measured the road.
  String? _distanceLeft(Road leg, double? progress) {
    final km = leg.km, minutes = leg.minutes;
    if (km == null || minutes == null) return null;
    final left = 1 - (progress ?? 0).clamp(0.0, 1.0);
    if (left <= 0) return 'Arrived';
    return tripLabel(km * left, minutes * left);
  }

  /// Rounds down to 1/60, about 50 m on a 3 km leg. Between steps the
  /// lines are the same objects as last frame, so the map plugin sends
  /// Android only the bike's new position; a new line every frame is what
  /// made the bike stutter. The bike itself still moves every frame.
  static double _step(double t) => (t * 60).floor() / 60;

  Marker _marker(String id, LatLng at, BitmapDescriptor icon, {int z = 0}) {
    return Marker(
      markerId: MarkerId(id),
      position: at,
      icon: icon,
      anchor: const Offset(0.5, 0.5),
      zIndexInt: z,
      // A tap would otherwise move the camera to the marker.
      consumeTapEvents: true,
    );
  }
}

double _dist(LatLng a, LatLng b) {
  final dx = (a.longitude - b.longitude) * math.cos(a.latitude * math.pi / 180);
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

class _Icons {
  const _Icons({
    required this.kitchen,
    required this.home,
    required this.riderEast,
    required this.riderWest,
  });
  final BitmapDescriptor kitchen;
  final BitmapDescriptor home;
  final BitmapDescriptor riderEast;
  final BitmapDescriptor riderWest;
}

/// Draws a [size] logical pixel square at the screen's density.
Future<BitmapDescriptor> _bitmap(
  double size,
  double ratio,
  void Function(Canvas canvas, Offset center) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(ratio);
  paint(canvas, Offset(size / 2, size / 2));
  final px = (size * ratio).ceil();
  final picture = recorder.endRecording();
  final image = await picture.toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return BitmapDescriptor.bytes(
    bytes!.buffer.asUint8List(),
    width: size,
    height: size,
  );
}

Future<BitmapDescriptor> _pinBitmap(
  IconData icon,
  double size,
  double ratio, {
  bool lit = false,
}) {
  final fill = lit ? Sw.accent : Sw.surface1;
  final ring = lit ? Sw.onAccent : Sw.lineStrong;
  final ink = lit ? Sw.onAccent : Sw.text;
  return _bitmap(size, ratio, (canvas, center) {
    canvas.drawCircle(center, size / 2, Paint()..color = fill);
    canvas.drawCircle(
      center,
      size / 2 - 1,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size * 0.54,
          color: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
    glyph.dispose();
  });
}

/// A motorbike in a badge. It is mirrored rather than rotated to show its
/// direction, so it never rides upside down.
Future<BitmapDescriptor> _riderBitmap(
  double size,
  double ratio, {
  bool west = false,
}) {
  final fill = Sw.accent;
  final ink = Sw.onAccent;
  const icon = Icons.two_wheeler_rounded;
  return _bitmap(size, ratio, (canvas, center) {
    canvas.drawCircle(center, size / 2, Paint()..color = Colors.white);
    canvas.drawCircle(center, size / 2 - 2, Paint()..color = fill);
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size * 0.6,
          color: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.translate(center.dx, center.dy);
    if (west) canvas.scale(-1, 1);
    glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
    glyph.dispose();
  });
}

/// The map style for the current theme.
String get swMapStyle => Sw.isDark ? _darkStyle : _lightStyle;

// Quiet but readable: roads and places stay visible so the route has
// context; only buses and trains are hidden.
const _lightStyle = '''
[
  {"stylers": [{"saturation": -40}]},
  {"featureType": "poi", "elementType": "labels.icon", "stylers": [{"saturation": -60}, {"lightness": 10}]},
  {"featureType": "transit", "stylers": [{"visibility": "off"}]}
]
''';

const _darkStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#162125"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#b9c9d0"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#0a1519"}]},
  {"elementType": "labels.icon", "stylers": [{"saturation": -70}, {"lightness": -25}]},
  {"featureType": "poi", "elementType": "geometry", "stylers": [{"color": "#1b282d"}]},
  {"featureType": "poi.park", "elementType": "geometry", "stylers": [{"color": "#17302a"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#3a494f"}]},
  {"featureType": "road.arterial", "elementType": "geometry", "stylers": [{"color": "#465860"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#566a72"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#9fb1b8"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0a1519"}]},
  {"featureType": "transit", "stylers": [{"visibility": "off"}]}
]
''';
