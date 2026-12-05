import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'ui.dart';

/// The Swivt logo as a loader. The brand's idea is delivery in motion: the
/// arrow out of the "t" is the trip and the dot is the destination. So the
/// wordmark speeds in, rides along with speed lines behind it, and an orange
/// dot runs ahead to a pin that pings when it lands. Then it loops.
class SwivtLoader extends StatefulWidget {
  const SwivtLoader({super.key, this.height = 52, this.caption});

  /// Height of the wordmark. Everything else scales with it.
  final double height;
  final String? caption;

  @override
  State<SwivtLoader> createState() => _SwivtLoaderState();
}

class _SwivtLoaderState extends State<SwivtLoader>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..forward();
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final w = h * 1076 / 280; // the logo's aspect
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwLogo(height: h),
          ..._caption(),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_intro, _loop]),
          builder: (context, _) {
            final i = Curves.easeOutCubic.transform(_intro.value);
            final t = _loop.value;
            // A small bump twice per loop, like a bike over the road.
            final bump = -h * 0.05 * math.sin(t * 2 * math.pi * 2).abs();
            return SizedBox(
              width: w + h * 1.2,
              height: h * 1.9,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Speed lines trailing behind the wordmark.
                  for (var k = 0; k < 3; k++) _speedLine(h, t, k, i),
                  // The wordmark: slides in leaning forward, then rides.
                  Positioned(
                    left: h * 0.6 + (1 - i) * -h * 0.8,
                    top: h * 0.2 + bump * i,
                    child: Opacity(
                      opacity: i,
                      child: Transform(
                        alignment: Alignment.bottomLeft,
                        transform: Matrix4.skewX(-0.35 * (1 - i)),
                        child: ClipRect(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: i,
                            child: SwLogo(height: h),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // The trip: a track under the word, a dot running to a pin.
                  Positioned(
                    left: h * 0.6,
                    top: h * 1.45,
                    width: w,
                    height: h * 0.4,
                    child: Opacity(
                      opacity: i,
                      child: CustomPaint(painter: _TripPainter(t)),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        ..._caption(),
      ],
    );
  }

  List<Widget> _caption() => [
    if (widget.caption != null) ...[
      const SizedBox(height: 12),
      Text(widget.caption!, style: T.meta),
    ],
  ];

  Widget _speedLine(double h, double t, int k, double intro) {
    // Each line starts at a different phase and drifts left as it fades.
    final p = (t + k / 3) % 1.0;
    final len = h * (0.35 + 0.15 * k);
    final y = h * (0.45 + 0.28 * k);
    return Positioned(
      left: h * 0.45 - p * h * 0.6 - len,
      top: y,
      child: Opacity(
        opacity: intro * (1 - p) * 0.5,
        child: Container(
          width: len,
          height: math.max(2, h * 0.06),
          decoration: BoxDecoration(
            color: Sw.text,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      ),
    );
  }
}

class _TripPainter extends CustomPainter {
  _TripPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final start = 0.0;
    final end = size.width - size.height / 2;
    final track = Paint()
      ..color = Sw.text.withValues(alpha: 0.10)
      ..strokeWidth = math.max(2, size.height * 0.14)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(start, y), Offset(end, y), track);

    // The run takes 70% of the loop, then the pin pings.
    final run = Curves.easeInOutCubic.transform((t / 0.7).clamp(0.0, 1.0));
    final x = start + (end - start) * run;
    final done = Paint()
      ..color = Sw.accent
      ..strokeWidth = track.strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(start, y), Offset(x, y), done);

    final r = size.height * 0.26;
    // Destination: a hollow ring that fills when the dot arrives.
    canvas.drawCircle(
      Offset(end, y),
      r,
      Paint()
        ..color = Sw.accent.withValues(alpha: run >= 1 ? 1 : 0.35)
        ..style = run >= 1 ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (t > 0.7) {
      final p = (t - 0.7) / 0.3;
      canvas.drawCircle(
        Offset(end, y),
        r + p * size.height * 0.9,
        Paint()
          ..color = Sw.accent.withValues(alpha: (1 - p) * 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    if (run < 1) {
      canvas.drawCircle(Offset(x, y), r, Paint()..color = Sw.accent);
    }
  }

  @override
  bool shouldRepaint(_TripPainter old) => old.t != t;
}
