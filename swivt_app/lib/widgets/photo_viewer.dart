import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import 'art.dart';

// Carried over from evens, for DumaBuy's bundled food photos.

/// One photo in a [showPhotoViewer] set.
class ViewerPhoto {
  const ViewerPhoto(this.url, {this.caption});

  /// An asset path, like `assets/food/nsima_0.jpg`.
  final String url;
  final String? caption;
}

/// The hero tag for photo [index] of the set named [scope].
Object photoHeroTag(Object scope, int index) => (scope, index);

/// Opens [photos] full screen at [initialIndex].
///
/// The tapped thumbnail grows out of its place on the page (wrap thumbnails
/// in [PhotoThumbHero] with the same [scope]) and shrinks back there on
/// close. Swipe sideways between photos, pinch or double-tap to zoom, and
/// with the photo at rest drag it down — a flick or a long pull closes.
///
/// Only the first [heroCount] photos have a thumbnail on the page; the rest
/// fade out on close instead of flying back to a spot that isn't there.
Future<void> showPhotoViewer(
  BuildContext context, {
  required List<ViewerPhoto> photos,
  required int initialIndex,
  required Object scope,
  int? heroCount,
}) {
  final reduced = MediaQuery.of(context).disableAnimations;
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.transparent,
      transitionDuration: Duration(milliseconds: reduced ? 150 : 300),
      reverseTransitionDuration: Duration(milliseconds: reduced ? 120 : 250),
      pageBuilder: (context, animation, _) => _PhotoViewer(
        photos: photos,
        initialIndex: initialIndex,
        scope: scope,
        heroCount: heroCount ?? photos.length,
        routeAnimation: animation,
      ),
    ),
  );
}

/// Marks a thumbnail as the place photo [index] of [scope] flies from and
/// back to. [radius] is the thumbnail's corner radius, which the photo
/// unrounds from on the way out and rounds back to on the way in.
class PhotoThumbHero extends StatelessWidget {
  const PhotoThumbHero({
    super.key,
    required this.scope,
    required this.index,
    required this.url,
    required this.child,
    this.radius = 14,
  });

  final Object scope;
  final int index;
  final String url;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => HeroMode(
    enabled: !MediaQuery.of(context).disableAnimations,
    child: Hero(
      tag: photoHeroTag(scope, index),
      flightShuttleBuilder: _photoFlightShuttle(url, radius),
      child: child,
    ),
  );
}

/// Flies a photo between a cropped thumbnail and its whole shape in the
/// viewer. Cover-fitting the image to the flight rect means it starts as the
/// same crop the thumbnail showed and ends as the whole photo, with no jump
/// at either end.
HeroFlightShuttleBuilder _photoFlightShuttle(String url, double radius) =>
    (_, animation, _, _, _) => AnimatedBuilder(
      animation: animation,
      builder: (_, child) => ClipRRect(
        borderRadius: BorderRadius.circular(radius * (1 - animation.value)),
        child: child,
      ),
      child: Image(
        image: photoFrom(url),
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
    );

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.photos,
    required this.initialIndex,
    required this.scope,
    required this.heroCount,
    required this.routeAnimation,
  });

  final List<ViewerPhoto> photos;
  final int initialIndex;
  final Object scope;
  final int heroCount;
  final Animation<double> routeAnimation;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer>
    with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _page = widget.initialIndex;

  /// The photo's vertical offset while it's dragged towards closing, in
  /// pixels. Unbounded so a spring can carry it back past zero smoothly.
  late final _drag = AnimationController.unbounded(vsync: this);

  /// While the current photo is zoomed in, one finger pans it instead of
  /// dragging the viewer closed or paging.
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  // Grabbing the photo mid-spring takes it from where it is on screen.
  void _dragStart(DragStartDetails _) => _drag.stop();

  void _dragUpdate(DragUpdateDetails details) =>
      _drag.value += details.delta.dy;

  void _dragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dy;
    final height = MediaQuery.sizeOf(context).height;
    // Where the photo would come to rest if let go with this momentum.
    const decay = 0.998;
    final projected = _drag.value + velocity / 1000 * decay / (1 - decay);
    if (projected.abs() > height * 0.3) {
      HapticFeedback.lightImpact();
      _close();
      return;
    }
    if (MediaQuery.of(context).disableAnimations) {
      _drag.value = 0;
      return;
    }
    // Settle back carrying the finger's speed, with no overshoot.
    const response = 0.3;
    final spring = SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: pow(2 * pi / response, 2).toDouble(),
      ratio: 1,
    );
    _drag.animateWith(SpringSimulation(spring, _drag.value, 0, velocity));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final photos = widget.photos;
    final caption = photos[_page].caption?.trim();

    final viewer = AnimatedBuilder(
      animation: Listenable.merge([_drag, widget.routeAnimation]),
      builder: (context, child) {
        // The backdrop thins as the photo is pulled away, showing the page
        // it will return to.
        final pull = (_drag.value.abs() / (size.height * 0.5)).clamp(0.0, 1.0);
        final backdrop = widget.routeAnimation.value * (1 - pull * 0.8);
        return ColoredBox(
          color: Colors.black.withValues(alpha: backdrop),
          child: child,
        );
      },
      child: Stack(
        children: [
          GestureDetector(
            onVerticalDragStart: _zoomed ? null : _dragStart,
            onVerticalDragUpdate: _zoomed ? null : _dragUpdate,
            onVerticalDragEnd: _zoomed ? null : _dragEnd,
            child: AnimatedBuilder(
              animation: _drag,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, _drag.value),
                child: child,
              ),
              child: PageView.builder(
                controller: _pages,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                itemCount: photos.length,
                onPageChanged: (page) => setState(() {
                  _page = page;
                  _zoomed = false;
                }),
                itemBuilder: (context, i) {
                  final photo = _ZoomablePhoto(
                    url: photos[i].url,
                    heroTag: photoHeroTag(widget.scope, i),
                    label: 'Photo ${i + 1} of ${photos.length}',
                    onZoomChanged: (zoomed) {
                      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
                    },
                  );
                  // No thumbnail to fly back to — fade with the backdrop.
                  return i < widget.heroCount
                      ? photo
                      : FadeTransition(
                          opacity: widget.routeAnimation,
                          child: photo,
                        );
                },
              ),
            ),
          ),
          // Controls fade with the backdrop, so they arrive after the photo
          // and leave before it.
          FadeTransition(
            opacity: widget.routeAnimation,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    _ScrimButton(
                      icon: Icons.close_rounded,
                      label: 'Close',
                      onTap: _close,
                    ),
                    const Spacer(),
                    if (photos.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_page + 1} / ${photos.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (caption != null && caption.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FadeTransition(
                opacity: widget.routeAnimation,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.7),
                          Colors.black.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 20),
                      child: Text(
                        caption,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(type: MaterialType.transparency, child: viewer),
    );
  }
}

/// Round icon button on a dark scrim, readable over any photo.
class _ScrimButton extends StatelessWidget {
  const _ScrimButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: Colors.white),
        ),
      ),
    ),
  );
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.url,
    required this.heroTag,
    required this.label,
    required this.onZoomChanged,
  });

  final String url;
  final Object heroTag;
  final String label;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  static const _doubleTapScale = 2.5;

  final _transform = TransformationController();
  late final _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  Animation<Matrix4>? _zoomTween;
  Offset _doubleTapAt = Offset.zero;

  /// The photo's pixel size, so it can be laid out at its own shape — the
  /// hero needs that rect to land on. Thumbnails already loaded the image,
  /// so it's normally known from the cache before the first frame.
  Size? _size;
  bool _failed = false;
  ImageStream? _stream;
  late final ImageStreamListener _listener;
  bool _initialised = false;

  @override
  void initState() {
    super.initState();
    _listener = ImageStreamListener((info, _) {
      final size = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      );
      info.dispose();
      _update(() => _size = size);
    }, onError: (_, _) => _update(() => _failed = true));
    _stream = photoFrom(widget.url).resolve(ImageConfiguration.empty)
      ..addListener(_listener);
    _zoom.addListener(() {
      if (_zoomTween case final tween?) _transform.value = tween.value;
    });
    _transform.addListener(_reportZoom);
    _initialised = true;
  }

  // A cached image reports synchronously inside initState, where setState
  // isn't allowed yet.
  void _update(VoidCallback change) {
    if (!_initialised) return change();
    if (mounted) setState(change);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _transform.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _reportZoom() =>
      widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.01);

  /// Zooms in around the tapped point, or back out if already zoomed.
  void _toggleZoom() {
    final zoomedIn = _transform.value.getMaxScaleOnAxis() > 1.01;
    final Matrix4 end;
    if (zoomedIn) {
      end = Matrix4.identity();
    } else {
      final p = _doubleTapAt;
      end = Matrix4.identity()
        ..translateByDouble(
          -p.dx * (_doubleTapScale - 1),
          -p.dy * (_doubleTapScale - 1),
          0,
          1,
        )
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    if (MediaQuery.of(context).disableAnimations) {
      _transform.value = end;
      return;
    }
    // Starts from wherever a pinch left the photo.
    _zoomTween = Matrix4Tween(
      begin: _transform.value,
      end: end,
    ).animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOutCubic));
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    final Widget photo;
    if (_failed) {
      photo = Icon(Icons.broken_image_outlined, color: Sw.text3, size: 40);
    } else if (size == null) {
      photo = SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(color: Sw.accent, strokeWidth: 2.5),
      );
    } else {
      photo = AspectRatio(
        aspectRatio: size.width / size.height,
        // No shuttle of its own: Flutter falls back to the thumbnail's, so
        // both directions round to the thumbnail's corners.
        child: Hero(
          tag: widget.heroTag,
          child: Image(
            image: photoFrom(widget.url),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            semanticLabel: widget.label,
          ),
        ),
      );
    }
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        maxScale: 4,
        onInteractionStart: (_) => _zoom.stop(),
        child: Center(child: photo),
      ),
    );
  }
}
