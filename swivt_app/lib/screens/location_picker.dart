import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../data/geocode.dart';
import '../data/locate.dart';
import '../data/place.dart';
import '../data/trip.dart';
import '../theme/theme.dart';
import '../widgets/map.dart';
import '../widgets/ui.dart';

/// A spot chosen on the map.
class PickedSpot {
  const PickedSpot(this.at, this.place);
  final LatLng at;
  final Place place;
}

/// Full-screen map: drag it under the pin, then confirm. Returns null if the
/// user backs out.
///
/// Opens at [initial], or else where the phone is.
Future<PickedSpot?> pickLocation(BuildContext context, {LatLng? initial}) {
  return Navigator.of(context).push<PickedSpot>(
    MaterialPageRoute(builder: (_) => _LocationPickerScreen(initial)),
  );
}

/// Close enough to see the street, wide enough to see where it is. SkyERide's
/// pin picker opens at the same span.
/// Opens close in: a drag then covers less ground, so the pin is easier to
/// put on a door rather than flung past it.
const _zoom = 17.5;

/// Groups one search's calls for Google's billing.
String _newSession() =>
    '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 32)}';

// Below about 2 m the camera is only settling, not being dragged.
const _moveThreshold = 0.00002;

bool _moved(LatLng a, LatLng b) =>
    (a.latitude - b.latitude).abs() > _moveThreshold ||
    (a.longitude - b.longitude).abs() > _moveThreshold;

class _LocationPickerScreen extends StatefulWidget {
  const _LocationPickerScreen(this.initial);
  final LatLng? initial;

  @override
  State<_LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<_LocationPickerScreen> {
  final _map = Completer<GoogleMapController>();
  late LatLng _target = widget.initial ?? homePin;

  /// The spot [_place] describes, or is being looked up for.
  LatLng? _settled;
  Place? _place;

  /// Looking up the address for where the pin now is.
  bool _looking = false;
  bool _dragging = false;
  bool _locating = false;
  bool _canLocate = false;
  Timer? _debounce;

  /// Only the latest lookup may answer; replies can arrive out of order.
  int _lookupId = 0;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  List<Suggestion> _found = const [];
  String _session = _newSession();
  bool _searching = false;
  Timer? _searchTimer;
  int _searchId = 0;

  /// Set once the user touches the map, so a late GPS fix doesn't pull it
  /// away from where they dragged it.
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) {
      _goToMe();
    } else {
      _checkPermission();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _checkPermission() async {
    final p = await Geolocator.checkPermission();
    if (mounted) {
      setState(
        () => _canLocate =
            p == LocationPermission.always ||
            p == LocationPermission.whileInUse,
      );
    }
  }

  /// Moves the map to the phone: at once to where it last was, then to a
  /// fresh fix when one arrives.
  Future<void> _goToMe() async {
    setState(() {
      _locating = true;
      _touched = false;
    });
    String? problem;
    try {
      if (!await allowLocation()) {
        problem = 'Turn on location access, or drag the map to your spot';
      } else {
        if (mounted) setState(() => _canLocate = true);
        final last = await lastPosition();
        if (last != null) await _show(last);
        final fresh = await freshPosition();
        if (fresh != null) await _show(fresh);
        if (last == null && fresh == null) {
          problem = 'Couldn\'t find you. Drag the map to your spot';
        }
      }
    } catch (_) {
      problem = 'Couldn\'t find you. Drag the map to your spot';
    }
    if (!mounted) return;
    setState(() => _locating = false);
    if (problem != null) toast(context, problem);
  }

  Future<void> _show(LatLng at) async {
    final map = await _map.future;
    if (!mounted || _touched) return;
    await map.animateCamera(CameraUpdate.newLatLngZoom(at, _zoom));
  }

  void _onMoveStarted() {
    _debounce?.cancel();
    setState(() => _dragging = true);
  }

  void _onIdle() {
    final target = _target;
    final settled = _settled;
    if (settled != null && !_moved(settled, target)) {
      setState(() => _dragging = false);
      return;
    }
    _settled = target;
    _lookupId++;
    _debounce?.cancel();
    setState(() {
      _dragging = false;
      _looking = true;
    });
    _debounce = Timer(const Duration(milliseconds: 400), () => _lookUp(target));
  }

  /// Suggests places as the user types, once typing pauses briefly.
  void _onSearchChanged(String text) {
    _searchTimer?.cancel();
    if (text.trim().length < 2) {
      _searchId++;
      setState(() {
        _found = const [];
        _searching = false;
      });
      return;
    }
    _searchTimer = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  Future<void> _runSearch() async {
    _searchTimer?.cancel();
    final text = _search.text.trim();
    if (text.length < 2) return;
    final id = ++_searchId;
    setState(() => _searching = true);
    final found = await suggestPlaces(text, session: _session, near: _target);
    if (!mounted || id != _searchId) return;
    setState(() {
      _searching = false;
      _found = found;
    });
  }

  Future<void> _goToFound(Suggestion place) async {
    _searchFocus.unfocus();
    _searchId++;
    setState(() {
      _found = const [];
      _searching = true;
      _search.text = place.name;
    });
    // OpenStreetMap suggestions come with their spot; Google's are fetched.
    final known = place.at;
    final at = known != null
        ? LatLng(known.$1, known.$2)
        : await placeLocation(place.id, session: _session);
    // The session ends with the pick; the next search starts a new one.
    _session = _newSession();
    if (!mounted) return;
    setState(() => _searching = false);
    if (at == null) {
      toast(context, 'Couldn\'t open that place. Try again');
      return;
    }
    _touched = true;
    // The pick is the address: its own name, not what a reverse lookup of
    // the spot would call it. Settling here stops the camera's idle from
    // replacing it.
    _debounce?.cancel();
    final id = ++_lookupId;
    final comma = place.detail.indexOf(',');
    setState(() {
      _settled = at;
      _target = at;
      _looking = false;
      _place = Place(
        place.name,
        comma > 0 ? place.detail.substring(0, comma) : place.detail,
      );
    });
    final map = await _map.future;
    if (!mounted) return;
    await map.animateCamera(CameraUpdate.newLatLngZoom(at, _zoom));
    // Google's area for the spot (a neighbourhood, say) is a better second
    // line than the search's; the name stays.
    final looked = await lookUpPlace(at.latitude, at.longitude);
    // A failed lookup falls back to a default area; keep the search's then.
    if (!mounted ||
        id != _lookupId ||
        looked.area == placeFromGoogle(const []).area) {
      return;
    }
    setState(() => _place = Place(place.name, looked.area, looked.city));
  }

  Future<void> _lookUp(LatLng at) async {
    final id = ++_lookupId;
    final place = await lookUpPlace(at.latitude, at.longitude);
    if (mounted && id == _lookupId) {
      setState(() {
        _place = place;
        _looking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = _place;
    final ready = place != null && !_dragging && !_looking;
    // The last address stays up, dimmed, until the new one arrives.

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              // The map runs on under the sheet's rounded top corners.
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: -_tuck,
                  child: Listener(
                    onPointerDown: (_) => _touched = true,
                    child: GoogleMap(
                      initialCameraPosition: CameraPosition(
                        target: _target,
                        zoom: _zoom,
                      ),
                      style: swMapStyle,
                      onMapCreated: _map.complete,
                      onCameraMoveStarted: _onMoveStarted,
                      onCameraMove: (c) => _target = c.target,
                      onCameraIdle: _onIdle,
                      myLocationEnabled: _canLocate,
                      myLocationButtonEnabled: false,
                      zoomControlsEnabled: false,
                      mapToolbarEnabled: false,
                      compassEnabled: true,
                      // Keeps the camera's centre on the pin, above the tuck.
                      padding: const EdgeInsets.only(bottom: _tuck),
                    ),
                  ),
                ),
                // The pin stays put, its tip on the centre of the map.
                IgnorePointer(
                  child: Center(
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // The exact spot, so a small pin still aims well.
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: Sw.onAccent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                        // Lifts while the map moves, and drops when it stops.
                        AnimatedSlide(
                          duration: const Duration(milliseconds: 150),
                          offset: Offset(0, _dragging ? -0.68 : -0.5),
                          child: Icon(
                            Icons.location_on_rounded,
                            size: 36,
                            color: Sw.accent,
                            shadows: const [
                              Shadow(color: Colors.black38, blurRadius: 6),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: MediaQuery.paddingOf(context).top + 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _MapButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Back',
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: _searchBox()),
                        ],
                      ),
                      if (_found.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _results(),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: _MapButton(
                    icon: Icons.my_location_rounded,
                    tooltip: 'Use my current location',
                    busy: _locating,
                    onPressed: _goToMe,
                  ),
                ),
              ],
            ),
          ),
          _sheet(place, ready),
        ],
      ),
    );
  }
}

/// How far the map runs under the sheet, so its corners show map.
const _tuck = 24.0;

extension on _LocationPickerScreenState {
  /// A fixed sheet: it has the notch of one but can't be dragged or
  /// dismissed. The address under the pin is the thing it shows off.
  Widget _sheet(Place? place, bool ready) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Sw.surface1,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: Sw.isDark
            ? null
            : const [BoxShadow(color: Color(0x1A000000), blurRadius: 16)],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Sw.text4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Where should we deliver?', style: T.heading),
              const SizedBox(height: 4),
              Text('Move the map to put the pin on your door', style: T.meta),
              const SizedBox(height: 16),
              // The address under the pin, dimmed while a new one loads.
              AnimatedOpacity(
                duration: Sw.fast,
                opacity: ready ? 1 : 0.55,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Sw.surface2,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Sw.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.location_on_rounded,
                          size: 20,
                          color: Sw.accentInk,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              place == null
                                  ? 'Finding the address'
                                  : (place.line.isEmpty
                                        ? place.area
                                        : place.line),
                              style: T.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              place == null || place.line.isEmpty
                                  ? 'Lilongwe'
                                  : place.area,
                              style: T.meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ToastClear(
                child: SwButton(
                  'Deliver here',
                  onPressed: ready
                      ? () => Navigator.pop(
                          context,
                          PickedSpot(_settled!, place!),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchBox() {
    return Material(
      color: Sw.surface1,
      elevation: 4,
      shape: StadiumBorder(side: BorderSide(color: Sw.line)),
      child: TextField(
        controller: _search,
        focusNode: _searchFocus,
        onChanged: _onSearchChanged,
        onSubmitted: (_) => _runSearch(),
        textInputAction: TextInputAction.search,
        style: T.label.regular,
        decoration: InputDecoration(
          hintText: 'Search a place or street',
          hintStyle: T.small,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(0, 14, 16, 14),
          // A snug icon slot, so the text gets the width.
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: Icon(Icons.search_rounded, size: 20, color: Sw.text3),
          ),
          prefixIconConstraints: const BoxConstraints(minHeight: 20),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 44,
            minHeight: 44,
          ),
          suffixIcon: _searching
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Sw.accent,
                    ),
                  ),
                )
              : _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: Icon(Icons.close_rounded, color: Sw.text3),
                  onPressed: () {
                    _search.clear();
                    _onSearchChanged('');
                  },
                ),
        ),
      ),
    );
  }

  Widget _results() {
    // A step lighter than the search box, so the list doesn't melt into it
    // or the map.
    return Material(
      color: Sw.surface2,
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final f in _found.take(5))
            ListTile(
              leading: Icon(Icons.location_on_outlined, color: Sw.text2),
              title: Text(f.name, style: T.label),
              subtitle: f.detail.isEmpty
                  ? null
                  : Text(
                      f.detail,
                      style: T.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              onTap: () => _goToFound(f),
            ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Sw.surface1,
      shape: CircleBorder(side: BorderSide(color: Sw.line)),
      elevation: 4,
      child: IconButton(
        tooltip: tooltip,
        onPressed: busy ? null : onPressed,
        icon: busy
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Sw.accent,
                ),
              )
            : Icon(icon, color: Sw.text),
      ),
    );
  }
}
