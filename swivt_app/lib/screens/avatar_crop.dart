import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../theme/theme.dart';
import '../widgets/ui.dart';

/// Full-screen avatar cropper modeled on WhatsApp's UX, carried over from
/// evens and drawn in DumaBuy's theme.
///
///   ┌─────────────────────────────────────────────────┐
///   │                                                 │
///   │      uniform dim over everything outside        │
///   │             the square crop frame               │
///   │                                                 │
///   │       ╔═════════════════════════════╗           │
///   │       ║         circle hint         ║           │
///   │       ║       (final avatar)        ║           │
///   │       ║                             ║           │
///   │       ║      ⌜             ⌝        ║           │
///   │       ║                             ║           │
///   │       ║         photo here          ║           │
///   │       ║                             ║           │
///   │       ║      ⌞             ⌟        ║           │
///   │       ╚═════════════════════════════╝           │
///   │                                                 │
///   │    [   Cancel   ] [   Use photo   ✓ ]           │
///   └─────────────────────────────────────────────────┘
///
/// Three coordinate spaces are at play:
///
///   * **viewport**  — local pixels of the painted canvas (constraints
///                     from LayoutBuilder, minus the bottom CTA strip).
///   * **imageRect** — sub-rect of the viewport where the orientation-
///                     baked source image is drawn (BoxFit.contain math).
///   * **srcImage**  — pixel coords of the orientation-baked source file
///                     on disk.
///
/// Invariant: `_cropRect` is always square and always contained within
/// `_imageRect`. `srcImage = (viewport ↔ imageRect ↔ srcImage)` is a
/// single uniform scale, derived once per layout.
///
/// **Single decode invariant.** The original source file may have EXIF
/// orientation set (very common on portrait phone photos). To prevent
/// the displayed pixels and the cropped pixels from disagreeing on
/// orientation, we bake EXIF ONCE on entry, write the rotated bytes to
/// a temp JPEG, and treat *that* file as the only source. Both the
/// ui.Image used for display and the final `copyCrop` read from it.
///
/// **Push with `fullscreenDialog: true`** so iOS' Cupertino edge-swipe
/// gesture is disabled — without that, dragging the top-left corner
/// handle can race the back-swipe arena and pop the screen mid-crop.
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({
    super.key,
    required this.sourceFile,
    this.outputSize = 720,
    this.jpegQuality = 85,
  });

  /// The picked image, as returned by `image_picker`. Typically already
  /// bounded to <=1080×1080 by the caller; we re-encode after EXIF bake
  /// regardless.
  final File sourceFile;

  /// Side of the final square JPEG. 720 is a 6.5× oversample of the
  /// 110px on-profile avatar, plenty for retina.
  final int outputSize;

  /// 85 keeps avatar payload around 80–140 KB — half the size of q90
  /// with no perceptible difference at the display sizes used.
  final int jpegQuality;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

/// Which thing the user is currently dragging, if any.
enum _DragMode { tl, tr, bl, br, body }

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  // ─── Source-of-truth file + decoded handle ────────────────────────────
  File? _bakedFile;
  ui.Image? _decoded;
  Size? _srcSize;
  String? _fatalError;

  // ─── Layout-derived state (recomputed in LayoutBuilder) ───────────────
  Rect? _imageRect;
  Rect? _cropRect;

  // ─── Gesture state ────────────────────────────────────────────────────
  _DragMode? _drag;
  // For corner drags, the OPPOSITE corner stays anchored. Captured once
  // at gesture start so a noisy mid-gesture cropRect mutation doesn't
  // shift the anchor underneath the finger.
  Offset _dragAnchor = Offset.zero;

  // ─── Export state ─────────────────────────────────────────────────────
  bool _exporting = false;
  // Incremented on every export attempt and on dispose. If the isolate
  // returns and the token has moved, the result file is deleted and
  // discarded silently — defends against the "user retried while the
  // first encode was still running" race.
  int _exportToken = 0;

  // ─── Tunables ─────────────────────────────────────────────────────────
  // Min usable side measured in BOTH viewport px (for finger comfort)
  // and source px (so the encoded avatar never upscales mush). The
  // larger of the two is enforced. 256 srcPx at 720 output = ~2.8×
  // upscale worst-case, still acceptable.
  static const double _minSideViewport = 96.0;
  static const int _minSideSrcPx = 256;
  // Hit radius around each corner. 36pt ≈ 72pt diameter, comfortable
  // for adult thumbs and above Material's 48pt minimum.
  static const double _handleHitRadius = 36.0;
  static const double _handleLen = 22.0;
  static const double _handleThick = 3.0;

  @override
  void initState() {
    super.initState();
    _bakeAndLoad();
  }

  @override
  void dispose() {
    // Stale isolate results from previous attempts mustn't try to
    // setState us after we're gone. Bumping the token causes them to
    // be discarded.
    _exportToken += 1;
    _decoded?.dispose();
    // Best-effort cleanup of the baked-orientation tmp file. The OS
    // would eventually purge it; we just don't leave litter.
    final f = _bakedFile;
    if (f != null) {
      // Fire-and-forget — we can't await in dispose.
      f.delete().catchError((_) => f);
    }
    super.dispose();
  }

  /// Reads the source bytes, bakes EXIF orientation in a worker
  /// isolate, writes the result to a normalized tmp JPEG, then decodes
  /// that file once for display. After this completes, the displayed
  /// pixels and the cropper coords share a single coordinate system.
  Future<void> _bakeAndLoad() async {
    try {
      // Path-based dispatch — avoids copying bytes across the isolate
      // boundary. The picked file is in app temp, reachable from any
      // isolate.
      final bakedBytes = await compute(
        _bakeOrientationFromPath,
        widget.sourceFile.path,
      );
      if (!mounted) return;
      if (bakedBytes == null) {
        setState(() => _fatalError = "Couldn't open this photo.");
        return;
      }

      final tmp = await getTemporaryDirectory();
      final ts = DateTime.now().microsecondsSinceEpoch;
      final outFile = File('${tmp.path}/avatar_baked_$ts.jpg');
      await outFile.writeAsBytes(bakedBytes);

      // Decode once for display via the platform codec — GPU-backed
      // ui.Image, cheap to draw.
      final codec = await ui.instantiateImageCodec(bakedBytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        try {
          await outFile.delete();
        } catch (_) {}
        return;
      }
      setState(() {
        _bakedFile = outFile;
        _decoded = frame.image;
        _srcSize = Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _fatalError = "Couldn't open this photo.");
    }
  }

  // ─────────────────────────── Layout helpers ───────────────────────────

  /// Centered BoxFit.contain rect for the source inside [canvas].
  Rect _computeImageRect(Size canvas) {
    final src = _srcSize!;
    final canvasAspect = canvas.width / canvas.height;
    final srcAspect = src.width / src.height;
    final double w, h;
    if (srcAspect > canvasAspect) {
      // Image is relatively wider — fit width, letterbox top/bottom.
      w = canvas.width;
      h = canvas.width / srcAspect;
    } else {
      h = canvas.height;
      w = canvas.height * srcAspect;
    }
    final left = (canvas.width - w) / 2;
    final top = (canvas.height - h) / 2;
    return Rect.fromLTWH(left, top, w, h);
  }

  /// Initial crop = 94% of the largest centered square in imageRect.
  /// The slight inset gives the user immediate expand-AND-shrink room,
  /// so the corner handles feel interactive from frame one.
  Rect _initialCropFor(Rect imageRect) {
    final maxSide = math.min(imageRect.width, imageRect.height);
    final side = maxSide * 0.94;
    return Rect.fromCenter(center: imageRect.center, width: side, height: side);
  }

  /// Per-image min crop side. The larger of:
  ///   * a finger-comfort floor (96pt)
  ///   * the source-pixel floor expressed in viewport units
  /// Capped at the biggest square the imageRect itself permits — a tiny
  /// source image just can't enforce a 96pt minimum and we shouldn't
  /// crash `clamp(min, max)` when max < min.
  double _minSideForImage(Rect ir) {
    final maxSide = math.min(ir.width, ir.height);
    final scale = ir.width / _srcSize!.width; // = ir.height/srcH (fit:contain)
    final srcFloorViewport = _minSideSrcPx * scale;
    final desired = math.max(_minSideViewport, srcFloorViewport);
    return math.min(desired, maxSide);
  }

  // ─────────────────────────── Gesture handling ─────────────────────────

  /// Closest corner within `_handleHitRadius`, or null. Closest-wins
  /// rather than first-match — at the minimum frame size, opposing hit
  /// circles can overlap and first-match would let the wrong corner
  /// hijack the gesture.
  _DragMode? _hitCorner(Offset p) {
    final r = _cropRect!;
    final candidates = <(_DragMode, Offset)>[
      (_DragMode.tl, r.topLeft),
      (_DragMode.tr, r.topRight),
      (_DragMode.bl, r.bottomLeft),
      (_DragMode.br, r.bottomRight),
    ];
    _DragMode? best;
    double bestDist = double.infinity;
    for (final (mode, c) in candidates) {
      final d = (p - c).distance;
      if (d < bestDist) {
        bestDist = d;
        best = mode;
      }
    }
    return bestDist <= _handleHitRadius ? best : null;
  }

  Offset _oppositeCorner(_DragMode mode, Rect r) {
    return switch (mode) {
      _DragMode.tl => r.bottomRight,
      _DragMode.tr => r.bottomLeft,
      _DragMode.bl => r.topRight,
      _DragMode.br => r.topLeft,
      _DragMode.body => r.center,
    };
  }

  void _onPanStart(DragStartDetails d) {
    if (_cropRect == null || _imageRect == null) return;
    final corner = _hitCorner(d.localPosition);
    if (corner != null) {
      setState(() {
        _drag = corner;
        _dragAnchor = _oppositeCorner(corner, _cropRect!);
      });
      HapticFeedback.selectionClick();
    } else if (_cropRect!.contains(d.localPosition)) {
      setState(() => _drag = _DragMode.body);
    } else {
      _drag = null;
    }
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final drag = _drag;
    if (drag == null || _cropRect == null || _imageRect == null) return;

    if (drag == _DragMode.body) {
      // Per-axis clamp on translation: if the user drags diagonally
      // into a wall, the frame slides along the perpendicular axis
      // instead of stopping cold.
      var r = _cropRect!.shift(d.delta);
      final ir = _imageRect!;
      final dx = (r.left < ir.left)
          ? ir.left - r.left
          : (r.right > ir.right ? ir.right - r.right : 0.0);
      final dy = (r.top < ir.top)
          ? ir.top - r.top
          : (r.bottom > ir.bottom ? ir.bottom - r.bottom : 0.0);
      r = r.shift(Offset(dx, dy));
      setState(() => _cropRect = r);
      return;
    }

    // Corner drag. The geometry is per-corner: each corner has its own
    // "expand direction" and the formulas have to flip sign accordingly
    // — spelling each one out so a refactor doesn't accidentally invert
    // a subtraction.
    final p = d.localPosition;
    final a = _dragAnchor;
    final ir = _imageRect!;
    final minSide = _minSideForImage(ir);

    // Step 1: clamp p so it can't cross past the anchor by less than
    // minSide on either axis. Without this, dragging past the anchor
    // would feed negative deltas into the max() below and the frame
    // would "invert" — the WhatsApp bug we explicitly avoid.
    final Offset pClamped = switch (drag) {
      _DragMode.tl => Offset(
        math.min(p.dx, a.dx - minSide),
        math.min(p.dy, a.dy - minSide),
      ),
      _DragMode.tr => Offset(
        math.max(p.dx, a.dx + minSide),
        math.min(p.dy, a.dy - minSide),
      ),
      _DragMode.bl => Offset(
        math.min(p.dx, a.dx - minSide),
        math.max(p.dy, a.dy + minSide),
      ),
      _DragMode.br => Offset(
        math.max(p.dx, a.dx + minSide),
        math.max(p.dy, a.dy + minSide),
      ),
      _DragMode.body => p,
    };

    // Step 2: side length = larger of the two axis distances from the
    // anchor in the expand direction. The larger-of-two rule means a
    // single-axis pull mirrors to keep the square locked; a diagonal
    // pull is dominated by whichever axis moved further.
    final double side = switch (drag) {
      _DragMode.tl => math.max(a.dx - pClamped.dx, a.dy - pClamped.dy),
      _DragMode.tr => math.max(pClamped.dx - a.dx, a.dy - pClamped.dy),
      _DragMode.bl => math.max(a.dx - pClamped.dx, pClamped.dy - a.dy),
      _DragMode.br => math.max(pClamped.dx - a.dx, pClamped.dy - a.dy),
      _DragMode.body => 0,
    };

    // Step 3: max side = the largest square that still fits between
    // the anchor and the image edge on BOTH axes. Symmetric — preserves
    // squareness even when the image_rect is non-square (portrait fit
    // in a landscape viewport).
    final double maxSide = switch (drag) {
      _DragMode.tl => math.min(a.dx - ir.left, a.dy - ir.top),
      _DragMode.tr => math.min(ir.right - a.dx, a.dy - ir.top),
      _DragMode.bl => math.min(a.dx - ir.left, ir.bottom - a.dy),
      _DragMode.br => math.min(ir.right - a.dx, ir.bottom - a.dy),
      _DragMode.body => 0,
    };

    // Guard against the .clamp(min, max) assertion: if the image is so
    // small that no square the minSide can fit, fall back to whatever
    // maxSide allows. The frame becomes un-resizable in this corner
    // but doesn't crash.
    final double safeMin = math.min(minSide, maxSide);
    final double clamped = side.clamp(safeMin, math.max(safeMin, maxSide));

    // Step 4: rebuild the rect anchored at the opposite corner, growing
    // in the direction of the dragged corner.
    final Rect r = switch (drag) {
      _DragMode.tl => Rect.fromLTWH(
        a.dx - clamped,
        a.dy - clamped,
        clamped,
        clamped,
      ),
      _DragMode.tr => Rect.fromLTWH(a.dx, a.dy - clamped, clamped, clamped),
      _DragMode.bl => Rect.fromLTWH(a.dx - clamped, a.dy, clamped, clamped),
      _DragMode.br => Rect.fromLTWH(a.dx, a.dy, clamped, clamped),
      _DragMode.body => _cropRect!,
    };

    setState(() => _cropRect = r);
  }

  void _onPanEnd(DragEndDetails _) {
    if (_drag != null) {
      setState(() => _drag = null);
    }
  }

  // ─────────────────────────── Export ───────────────────────────────────

  Future<void> _confirm() async {
    if (_exporting) return;
    if (_bakedFile == null || _cropRect == null || _imageRect == null) return;
    if (_srcSize == null) return;

    final src = _srcSize!;
    final ir = _imageRect!;
    final cr = _cropRect!;

    // Round the side ONCE, then derive x/y by clamping the rounded
    // origin to fit the source dimensions minus the side. Independent
    // rounding of width and origin could otherwise overflow the source
    // by 1px, silently clip in copyCrop, and produce a non-square
    // output that copyResize would stretch.
    final scale = src.width / ir.width;
    final int side = (cr.width * scale).round().clamp(1, src.width.toInt());
    final int x = ((cr.left - ir.left) * scale).round().clamp(
      0,
      math.max(0, src.width.toInt() - side),
    );
    final int y = ((cr.top - ir.top) * scale).round().clamp(
      0,
      math.max(0, src.height.toInt() - side),
    );

    _exportToken += 1;
    final token = _exportToken;
    setState(() => _exporting = true);

    final docsDir = await getApplicationDocumentsDirectory();
    final args = _ExportArgs(
      sourcePath: _bakedFile!.path,
      x: x,
      y: y,
      side: side,
      outputSize: widget.outputSize,
      quality: widget.jpegQuality,
      docsPath: docsDir.path,
    );

    File? outFile;
    try {
      outFile = await compute(_exportCrop, args);
    } catch (_) {
      outFile = null;
    }

    // Cancellation / dispose: if the screen is gone or another export
    // has started after us, we throw away our result and don't pop —
    // the up-to-date attempt will pop on its own when it lands.
    if (!mounted) {
      if (outFile != null) {
        try {
          await outFile.delete();
        } catch (_) {}
      }
      return;
    }
    if (token != _exportToken) {
      if (outFile != null) {
        try {
          await outFile.delete();
        } catch (_) {}
      }
      return;
    }

    if (outFile == null) {
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save the cropped photo.")),
      );
      return;
    }
    Navigator.of(context).pop<File?>(outFile);
  }

  // ─────────────────────────── Build ────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final hasError = _fatalError != null;
    final canPop = _drag == null && !_exporting;

    return PopScope(
      // Block the system back gesture during a drag or while an export
      // is in flight. On iOS, the route should also be pushed with
      // fullscreenDialog: true so Cupertino's edge swipe is disabled —
      // that's the caller's responsibility (PopScope alone doesn't
      // catch it).
      canPop: canPop,
      child: Scaffold(
        backgroundColor: Sw.bg,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  // Reserve the bottom strip for the CTA bar. The
                  // painter and gesture detector both render only inside
                  // this padded box, so all coords stay viewport-local.
                  padding: const EdgeInsets.only(bottom: 110),
                  child: hasError ? _errorBody() : _cropBody(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _bottomBar(hasError: hasError),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorBody() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Sw.surface2,
                shape: BoxShape.circle,
                border: Border.all(color: Sw.line),
              ),
              child: Icon(
                Icons.broken_image_outlined,
                color: Sw.text2,
                size: 24,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _fatalError ?? 'Could not open this photo.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Sw.text,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'The file may be corrupted or in an unsupported format.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Sw.text2, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cropBody() {
    return LayoutBuilder(
      builder: (_, constraints) {
        if (_decoded == null || _srcSize == null) {
          return Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Sw.accent,
              ),
            ),
          );
        }

        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final ir = _computeImageRect(viewport);
        _imageRect = ir;
        // First-frame initialization. We don't re-init on subsequent
        // layouts unless the crop has somehow ended up outside the
        // image (e.g. a future rotation change) — keeping the user's
        // edits stable across rebuilds.
        if (_cropRect == null ||
            !ir.contains(_cropRect!.topLeft) ||
            !ir.contains(_cropRect!.bottomRight)) {
          _cropRect = _initialCropFor(ir);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Stack(
            children: [
              // Image first, behind the overlay.
              Positioned.fromRect(
                rect: ir,
                child: RawImage(image: _decoded, fit: BoxFit.fill),
              ),
              // Overlay: dim + circle hint + corner handles. RepaintBoundary
              // contains the per-frame repaint cost during pan to this
              // sub-tree only.
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _CropOverlayPainter(
                      cropRect: _cropRect!,
                      scrim: Colors.black.withValues(alpha: 0.62),
                      handleColor: Colors.white,
                      handleShadow: Colors.black.withValues(alpha: 0.55),
                      activeCorner: switch (_drag) {
                        _DragMode.tl ||
                        _DragMode.tr ||
                        _DragMode.bl ||
                        _DragMode.br => _drag,
                        _ => null,
                      },
                      handleLen: _handleLen,
                      handleThick: _handleThick,
                      dragging: _drag != null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _bottomBar({required bool hasError}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Sw.bg, Sw.bg.withValues(alpha: 0)],
          stops: const [0.55, 1.0],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: SwButton(
              'Cancel',
              kind: BtnKind.secondary,
              onPressed: _exporting
                  ? null
                  : () => Navigator.of(context).pop<File?>(null),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 9,
            child: SwButton(
              _exporting ? 'Saving…' : 'Use photo',
              icon: Icons.check_rounded,
              iconAfter: true,
              loading: _exporting,
              onPressed: (hasError || _decoded == null || _exporting)
                  ? null
                  : _confirm,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Painter ────────────────────────────────────

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter({
    required this.cropRect,
    required this.scrim,
    required this.handleColor,
    required this.handleShadow,
    required this.activeCorner,
    required this.handleLen,
    required this.handleThick,
    required this.dragging,
  });

  final Rect cropRect;
  final Color scrim;
  final Color handleColor;
  final Color handleShadow;
  final _DragMode? activeCorner;
  final double handleLen;
  final double handleThick;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    // 1) Uniform dim outside the crop frame — one path-combine pass.
    //    The corners of the square stay UNDIMMED (visible pixels). The
    //    inscribed circle is a hint only, not a brightness boundary.
    //    This is how WhatsApp actually renders it.
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()..addRect(cropRect);
    final dim = Path.combine(PathOperation.difference, outer, inner);
    canvas.drawPath(dim, Paint()..color = scrim);

    // 2) Inscribed circle hint — thin 1.4px stroke showing the final
    //    avatar shape. Brightens slightly while the user is interacting
    //    so it stays legible against the photo.
    final hintAlpha = dragging ? 1.0 : 0.7;
    canvas.drawCircle(
      cropRect.center,
      cropRect.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = handleColor.withValues(alpha: hintAlpha),
    );

    // 3) Hairline square outline. Hidden in resting state to keep the
    //    image breathing, faded in while dragging to make the "I am
    //    moving the FRAME, not the image" mental model explicit.
    if (dragging) {
      canvas.drawRect(
        cropRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = handleColor.withValues(alpha: 0.45),
      );
    }

    // 4) Corner L-handles. Each corner has its own arm directions —
    //    arms point into the FRAME, never out into the dim area.
    //    Drawn with a dark shadow underneath so they read on white
    //    photos and a clean white stroke on top.
    final corners = <(_DragMode, Offset, Offset, Offset)>[
      (_DragMode.tl, cropRect.topLeft, const Offset(1, 0), const Offset(0, 1)),
      (
        _DragMode.tr,
        cropRect.topRight,
        const Offset(-1, 0),
        const Offset(0, 1),
      ),
      (
        _DragMode.bl,
        cropRect.bottomLeft,
        const Offset(1, 0),
        const Offset(0, -1),
      ),
      (
        _DragMode.br,
        cropRect.bottomRight,
        const Offset(-1, 0),
        const Offset(0, -1),
      ),
    ];

    for (final (mode, corner, ux, uy) in corners) {
      final scale = (mode == activeCorner) ? 1.25 : 1.0;
      final len = handleLen * scale;
      final w = handleThick * scale;

      final shadowPaint = Paint()
        ..color = handleShadow
        ..style = PaintingStyle.stroke
        ..strokeWidth = w + 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        corner,
        corner + Offset(ux.dx * len, ux.dy * len),
        shadowPaint,
      );
      canvas.drawLine(
        corner,
        corner + Offset(uy.dx * len, uy.dy * len),
        shadowPaint,
      );

      final strokePaint = Paint()
        ..color = handleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        corner,
        corner + Offset(ux.dx * len, ux.dy * len),
        strokePaint,
      );
      canvas.drawLine(
        corner,
        corner + Offset(uy.dx * len, uy.dy * len),
        strokePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_CropOverlayPainter old) {
    return old.cropRect != cropRect ||
        old.scrim != scrim ||
        old.handleColor != handleColor ||
        old.handleShadow != handleShadow ||
        old.activeCorner != activeCorner ||
        old.handleLen != handleLen ||
        old.handleThick != handleThick ||
        old.dragging != dragging;
  }
}

// ─────────────────────────── Isolate workers ────────────────────────────

/// Read the source file inside the isolate, decode, bake EXIF, and
/// return JPEG bytes. Path-based dispatch keeps the bytes from being
/// copied across the isolate boundary. Returns null if decode fails.
Uint8List? _bakeOrientationFromPath(String path) {
  final bytes = File(path).readAsBytesSync();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final baked = img.bakeOrientation(decoded);
  // q92 here is the *intermediate* file — the final exported avatar
  // will re-encode at jpegQuality. This intermediate is short-lived
  // and just preserves enough fidelity for the user-selected crop.
  return Uint8List.fromList(img.encodeJpg(baked, quality: 92));
}

class _ExportArgs {
  const _ExportArgs({
    required this.sourcePath,
    required this.x,
    required this.y,
    required this.side,
    required this.outputSize,
    required this.quality,
    required this.docsPath,
  });
  final String sourcePath;
  final int x, y, side, outputSize, quality;
  final String docsPath;
}

/// Re-read the baked source, crop, resize, encode, write. Writes into
/// the app's documents dir (not OS temp) so the resulting File survives
/// a slow upload retry without being garbage-collected by the system.
/// The caller is responsible for moving/uploading and cleaning up.
File? _exportCrop(_ExportArgs a) {
  final bytes = File(a.sourcePath).readAsBytesSync();
  final src = img.decodeImage(bytes);
  if (src == null) return null;
  final cropped = img.copyCrop(
    src,
    x: a.x,
    y: a.y,
    width: a.side,
    height: a.side,
  );
  final sized = (a.side != a.outputSize)
      ? img.copyResize(
          cropped,
          width: a.outputSize,
          height: a.outputSize,
          interpolation: img.Interpolation.cubic,
        )
      : cropped;
  final encoded = img.encodeJpg(sized, quality: a.quality);
  final outPath =
      '${a.docsPath}/avatar_${DateTime.now().microsecondsSinceEpoch}.jpg';
  return File(outPath)..writeAsBytesSync(encoded);
}
