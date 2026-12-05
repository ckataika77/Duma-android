import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';

/// Slide the knob to the end to confirm. Used for steps that are hard to undo,
/// so a stray tap in a pocket or on a bumpy road doesn't trigger them.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm(this.label, {super.key, required this.onConfirm});
  final String label;

  /// Null shows the slider disabled.
  final VoidCallback? onConfirm;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  static const _h = 60.0;
  static const _knob = 48.0;
  double _x = 0;
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: Sw.med,
  )..addListener(() => setState(() => _x = _from * (1 - _back.value)));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onConfirm != null;
    return LayoutBuilder(
      builder: (context, c) {
        final max = c.maxWidth - _knob - 12;
        final t = max <= 0 ? 0.0 : (_x / max).clamp(0.0, 1.0);
        return Semantics(
          button: true,
          enabled: enabled,
          label: widget.label,
          onTap: widget.onConfirm,
          child: Container(
            height: _h,
            decoration: BoxDecoration(
              color: enabled ? Sw.surface2 : Sw.surface1,
              borderRadius: BorderRadius.circular(_h / 2),
              border: Border.all(color: Sw.line),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                // The travelled part, in the accent: the route line again.
                Positioned(
                  left: 6,
                  top: 6,
                  bottom: 6,
                  width: _knob + _x,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Sw.accent.withValues(alpha: enabled ? 0.16 : 0),
                      borderRadius: BorderRadius.circular(_knob / 2),
                    ),
                  ),
                ),
                Center(
                  child: Opacity(
                    opacity: 1 - t,
                    child: Text(
                      widget.label,
                      style: T.label.tint(enabled ? Sw.text : Sw.text3),
                    ),
                  ),
                ),
                Positioned(
                  left: 6 + _x,
                  child: GestureDetector(
                    onHorizontalDragUpdate: !enabled
                        ? null
                        : (d) => setState(
                            () => _x = (_x + d.delta.dx).clamp(0, max),
                          ),
                    onHorizontalDragEnd: !enabled
                        ? null
                        : (_) {
                            if (_x >= max * 0.92) {
                              HapticFeedback.mediumImpact();
                              setState(() => _x = 0);
                              widget.onConfirm!();
                            } else {
                              _from = _x;
                              _back.forward(from: 0);
                            }
                          },
                    child: Container(
                      width: _knob,
                      height: _knob,
                      decoration: BoxDecoration(
                        color: enabled ? Sw.accent : Sw.surface3,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: enabled ? Sw.onAccent : Sw.text4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Fills the status bar with the background once [child] scrolls past
/// [threshold], so text never runs under the clock. Below it, the map shows through.
class StatusScrim extends StatefulWidget {
  const StatusScrim({super.key, required this.child, this.threshold = 200});
  final Widget child;
  final double threshold;
  @override
  State<StatusScrim> createState() => _StatusScrimState();
}

class _StatusScrimState extends State<StatusScrim> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            final on =
                n.metrics.axis == Axis.vertical &&
                n.metrics.pixels > widget.threshold;
            if (on != _on) setState(() => _on = on);
            return false;
          },
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: Sw.fast,
              color: _on ? Sw.bg : Sw.bg.withValues(alpha: 0),
            ),
          ),
        ),
      ],
    );
  }
}
