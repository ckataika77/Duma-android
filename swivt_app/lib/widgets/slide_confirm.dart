import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:morphnext/morphnext.dart';

import '../theme/theme.dart';

/// Slide the thumb across to confirm, as in SkyERide's "Book Ride".
///
/// At rest the thumb nudges right every few seconds to show it moves. Dragging
/// fades the label and chevrons and brightens the track; letting go past
/// [_commitAt] of the way snaps it home and calls [onConfirmed], anything
/// short of that springs back. Screen readers get a plain button.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.loading = false,
  });

  final String label;

  /// Null disables the slider.
  final VoidCallback? onConfirmed;
  final bool loading;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

const _height = 58.0;
const _thumb = 48.0;
const _inset = 5.0;
const _commitAt = 0.65;

class _SlideToConfirmState extends State<SlideToConfirm>
    with TickerProviderStateMixin {
  /// 0 at rest, 1 at the far end.
  late final _pos = AnimationController(vsync: this);
  late final _nudge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  /// Arrow to check: starts turning halfway across, done just before the end.
  late final _morph = _pos.drive(
    CurveTween(curve: const Interval(0.45, 0.92, curve: Curves.easeInOut)),
  );
  double _travel = 1;
  bool _dragging = false;

  bool get _enabled => widget.onConfirmed != null && !widget.loading;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncNudge();
  }

  @override
  void didUpdateWidget(SlideToConfirm old) {
    super.didUpdateWidget(old);
    if (widget.loading && !old.loading) _springTo(0);
    _syncNudge();
  }

  @override
  void dispose() {
    _pos.dispose();
    _nudge.dispose();
    super.dispose();
  }

  void _syncNudge() {
    final run =
        _enabled && !_dragging && !MediaQuery.disableAnimationsOf(context);
    if (run && !_nudge.isAnimating) {
      _nudge.repeat();
    } else if (!run && _nudge.isAnimating) {
      _nudge.stop();
      _nudge.value = 0;
    }
  }

  TickerFuture _springTo(double target) => _pos.animateWith(
    SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 420, damping: 30),
      _pos.value,
      target,
      0,
    ),
  );

  void _onStart(DragStartDetails _) {
    if (!_enabled) return;
    _dragging = true;
    _pos.stop();
    _syncNudge();
  }

  void _onUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    _pos.value = (_pos.value + d.delta.dx / _travel).clamp(0.0, 1.0);
  }

  Future<void> _onEnd(DragEndDetails d) async {
    if (!_dragging) return;
    _dragging = false;
    final flung = d.velocity.pixelsPerSecond.dx > 900;
    if (_pos.value >= _commitAt || (flung && _pos.value > 0.3)) {
      await _springTo(1);
      HapticFeedback.mediumImpact();
      widget.onConfirmed?.call();
      // If the screen stays (an error, say), the thumb goes home.
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted && !widget.loading) await _springTo(0);
    } else {
      await _springTo(0);
    }
    if (mounted) _syncNudge();
  }

  /// The idle hint: out 10 px and back in the first 40% of each loop.
  double _nudgeOffset() {
    final t = _nudge.value;
    if (t > 0.4) return 0;
    return math.sin(t / 0.4 * math.pi) * 10;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      hint: 'Slide right, or double tap, to confirm',
      onTap: enabled ? widget.onConfirmed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: widget.onConfirmed == null ? 0.5 : 1,
        child: LayoutBuilder(
          builder: (context, box) {
            _travel = math.max(1, box.maxWidth - _thumb - _inset * 2);
            return AnimatedBuilder(
              animation: Listenable.merge([_pos, _nudge]),
              builder: (context, _) {
                final p = _pos.value;
                final dx = p * _travel + (p == 0 ? _nudgeOffset() : 0);
                final fade = (1 - dx / 70).clamp(0.0, 1.0);
                return Container(
                  height: _height,
                  decoration: BoxDecoration(
                    color: Sw.accent,
                    borderRadius: BorderRadius.circular(_height / 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // The track lightens behind the thumb as it travels.
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: dx + _thumb + _inset * 2,
                        // A pill like the track, so its leading edge is round.
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22 * p),
                            borderRadius: BorderRadius.circular(_height / 2),
                          ),
                        ),
                      ),
                      if (widget.loading)
                        const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Sw.onAccent,
                          ),
                        )
                      else ...[
                        // The label blurs and dims as the thumb travels, but
                        // stays faintly readable rather than vanishing.
                        ImageFiltered(
                          enabled: p > 0.01,
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 2.6 * p,
                            sigmaY: 2.6 * p,
                          ),
                          child: Opacity(
                            opacity: 1 - 0.6 * p,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: _thumb + 16,
                              ),
                              // Shrinks rather than cutting off the price.
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  style: T.label.tint(Sw.onAccent),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 16,
                          child: Opacity(
                            opacity: fade * 0.55,
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: Sw.onAccent,
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: Sw.onAccent,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: _inset + dx,
                          child: GestureDetector(
                            onHorizontalDragStart: _onStart,
                            onHorizontalDragUpdate: _onUpdate,
                            onHorizontalDragEnd: _onEnd,
                            child: Container(
                              width: _thumb,
                              height: _thumb,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              // Follows the thumb, both ways.
                              child: MorphIcon(
                                from: Icons.arrow_forward_rounded,
                                to: Icons.check_rounded,
                                progress: _morph,
                                color: Sw.onAccent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
