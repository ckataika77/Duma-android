import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A count on a small accent coin, after malawi-jobs' DepthBadge: a darker
/// edge sits just under it for depth; it flips in when a count appears and
/// out on its edge when it goes, hops when the number changes, and the
/// digits roll up or down. Shows nothing at 0.
class CountBadge extends StatefulWidget {
  const CountBadge(this.count, {super.key, this.ring});
  final int count;

  /// A thin outline in the colour behind it, so it stands off an icon.
  final Color? ring;

  @override
  State<CountBadge> createState() => _CountBadgeState();
}

class _CountBadgeState extends State<CountBadge> with TickerProviderStateMixin {
  late final _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: widget.count > 0 ? 1 : 0,
  );
  late final _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// What the coin carries, kept while it flips away.
  late int _face = widget.count;
  bool _up = true;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(CountBadge old) {
    super.didUpdateWidget(old);
    final n = widget.count;
    if (n == old.count) return;
    if (n > 0) {
      _up = n > _face;
      setState(() => _face = n);
      if (old.count == 0) {
        _still ? _flip.value = 1 : _flip.forward();
      } else if (!_still) {
        _hop.forward(from: 0);
      }
    } else {
      _still ? _flip.value = 0 : _flip.reverse();
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _face > 99 ? '99+' : '$_face';
    final style = T.meta.fig.copyWith(
      fontSize: 10.5,
      height: 1,
      fontWeight: FontWeight.w700,
      color: Sw.onAccent,
    );
    final edge = Color.lerp(Sw.accent, Colors.black, 0.38)!;
    return Semantics(
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: Listenable.merge([_flip, _hop]),
        builder: (context, child) {
          final t = Curves.easeOutBack.transform(_flip.value.clamp(0.0, 1.0));
          if (_flip.value == 0) return const SizedBox.shrink();
          // Up and back down, like a coin tossed a few pixels.
          final hop = math.sin(_hop.value * math.pi);
          final grow = 0.35 + 0.65 * t + hop * 0.18;
          final turn = (1 - _flip.value).abs();
          return Opacity(
            opacity: ((_flip.value - 0.08) / 0.3).clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..translateByDouble(0.0, -hop * 5, 0.0, 1.0)
                ..rotateY((1 - t) * -150 * math.pi / 180)
                ..scaleByDouble(grow, grow, 1.0, 1.0),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // The coin's side: a sliver at rest, thicker in the air.
                  Positioned.fill(
                    child: Transform.translate(
                      offset: Offset(turn * 4, 1 + turn + hop * 1.5),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: edge,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                  child!,
                ],
              ),
            ),
          );
        },
        child: Container(
          constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
          padding: const EdgeInsets.symmetric(horizontal: 4.5),
          decoration: BoxDecoration(
            color: Sw.accent,
            borderRadius: BorderRadius.circular(999),
            border: widget.ring == null
                ? null
                : Border.all(color: widget.ring!, width: 1.5),
          ),
          alignment: Alignment.center,
          // The number rolls: up when it grows, down when it shrinks.
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: _still ? Duration.zero : Sw.med,
              transitionBuilder: (c, a) {
                final incoming = c.key == ValueKey(text);
                final from = Offset(0, (_up ? 1 : -1) * (incoming ? 1 : -1));
                return SlideTransition(
                  position: Tween(begin: from, end: Offset.zero).animate(a),
                  child: c,
                );
              },
              child: Text(text, key: ValueKey(text), style: style),
            ),
          ),
        ),
      ),
    );
  }
}
