import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import '../utils/format.dart';

/// The DumaBuy logo, from the brand files: "Buy" is black on light surfaces
/// and white on dark ones.
class SwLogo extends StatelessWidget {
  const SwLogo({super.key, this.height = 28});
  final double height;
  @override
  Widget build(BuildContext context) {
    return Image.asset(
      Sw.isDark
          ? 'assets/brand/dumabuy_dark.png'
          : 'assets/brand/dumabuy_light.png',
      height: height,
      semanticLabel: 'DumaBuy',
    );
  }
}

/// A plain evens card (kept under this name for callers): surface1, a
/// hairline border, radius 18. No gradient or top highlight.
class ShineCard extends StatelessWidget {
  const ShineCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) =>
      SwCard(padding: padding, radius: radius, onTap: onTap, child: child);
}

/// Shrinks its child slightly the instant a finger lands and eases back on
/// release (evens PressScale). Listens only, so it never steals the tap.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = 0.97,
  });
  final Widget child;
  final bool enabled;
  final double scale;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  Offset? _origin;

  void _set(bool down) {
    if (!widget.enabled || _down == down) return;
    setState(() => _down = down);
  }

  void _release() {
    _origin = null;
    _set(false);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _origin = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        final o = _origin;
        if (o != null && (e.position - o).distance > 12) _release();
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: reduced
            ? Duration.zero
            : Duration(milliseconds: _down ? 90 : 180),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Plain surface card with a hairline border. Pass [onTap] for tappable cards.
class SwCard extends StatelessWidget {
  const SwCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = Sw.rCard,
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: color ?? Sw.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: Sw.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
    return onTap == null ? card : PressScale(child: card);
  }
}

enum BtnKind { primary, secondary, quiet, danger }

class SwButton extends StatelessWidget {
  const SwButton(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.kind = BtnKind.primary,
    this.compact = false,
    this.small = false,
    this.loading = false,
    this.expand = true,
    this.iconAfter = false,
  });

  /// Put [icon] after the label (evens' rightIcon), e.g. a forward arrow.
  final bool iconAfter;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final BtnKind kind;

  /// md: 44 high, 14 text. [small] is sm: 36 high, 13 text. Default lg: 54.
  final bool compact;
  final bool small;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (bg, fg, side) = switch (kind) {
      BtnKind.primary when !enabled && !loading => (
        Color.lerp(Sw.accent, Sw.surface2, 0.55)!,
        Sw.onAccent.withValues(alpha: 0.55),
        BorderSide.none,
      ),
      BtnKind.primary => (Sw.accent, Sw.onAccent, BorderSide.none),
      BtnKind.secondary => (
        Colors.transparent,
        enabled ? Sw.text : Sw.text3,
        BorderSide(color: Sw.lineStrong, width: 1.2),
      ),
      BtnKind.quiet => (Colors.transparent, Sw.text2, BorderSide.none),
      BtnKind.danger => (
        Colors.transparent,
        Sw.danger,
        BorderSide(color: Sw.danger.withValues(alpha: 0.4), width: 1.2),
      ),
    };
    final h = small ? 36.0 : (compact ? 44.0 : 54.0);
    final fs = small ? 13.0 : (compact ? 14.0 : 15.5);
    final content = loading
        ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null && !iconAfter) ...[
                Icon(icon, size: 17, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.label.fig.copyWith(
                    color: fg,
                    fontSize: fs,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (icon != null && iconAfter) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 17, color: fg),
              ],
            ],
          );
    return PressScale(
      enabled: enabled,
      child: AnimatedOpacity(
        duration: Sw.fast,
        opacity: enabled || loading || kind == BtnKind.primary ? 1 : 0.5,
        child: SizedBox(
          height: h,
          width: expand ? double.infinity : null,
          child: Material(
            color: bg,
            shape: StadiumBorder(side: side),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: small ? 16 : 22),
                child: expand
                    ? Center(child: content)
                    : Center(widthFactor: 1, child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// evens CategoryChip: outline at rest, filled accent when selected.
class SwChip extends StatelessWidget {
  const SwChip(
    this.label, {
    super.key,
    this.selected = false,
    this.onTap,
    this.icon,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Sw.onAccent : Sw.text2;
    return PressScale(
      enabled: onTap != null,
      scale: 0.94,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? Sw.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Colors.transparent : Sw.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: T.small.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.1,
                  color: fg,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 4),
                Icon(trailing, size: 14, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
      child: Row(
        children: [
          Expanded(child: Text(title.toUpperCase(), style: T.caps)),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Text(action!, style: T.small.tint(Sw.text2)),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Sw.text3,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round icon button. [onImage] darkens it for use over food art and maps.
class RoundIcon extends StatelessWidget {
  const RoundIcon(
    this.icon, {
    super.key,
    this.onTap,
    this.onImage = false,
    this.dot = false,
    this.size = 44,
    this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool onImage;
  final bool dot;
  final double size;
  final Color? color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: onImage ? Colors.black.withValues(alpha: 0.38) : Sw.glass,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: size >= 40 ? 18 : size * 0.45,
            color: color ?? (onImage ? Colors.white : Sw.text),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PressScale(enabled: onTap != null, scale: 0.9, child: button),
          if (dot)
            Positioned(
              top: size * 0.2,
              right: size * 0.2,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: Sw.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: Sw.surface1, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BackChip extends StatelessWidget {
  const BackChip({super.key, this.onImage = false});
  final bool onImage;

  @override
  Widget build(BuildContext context) => RoundIcon(
    Icons.arrow_back_ios_new_rounded,
    onImage: onImage,
    tooltip: 'Back',
    onTap: () => Navigator.maybePop(context),
  );
}

/// Header row for pushed screens: back chip, centred title, optional action
/// on the right. Give it to a [BarPage], which frosts it.
class TopBar extends StatelessWidget {
  const TopBar(
    this.title, {
    super.key,
    this.subtitle,
    this.trailing,
    this.back = true,
    this.badge,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool back;

  /// A count shown in an orange pill next to the title.
  final int? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          if (back) const BackChip() else const SizedBox(width: 40),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: T.label.copyWith(
                          fontSize: 15.5,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badge != null && badge! > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Sw.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badge',
                          style: T.meta.fig.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Sw.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: T.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 40),
            child: Align(
              alignment: Alignment.centerRight,
              widthFactor: 1,
              child: trailing ?? const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

/// A filter pill with a count, as in the evens notifications screen.
/// Active is filled with the text colour; idle is an outline.
class CountTab extends StatelessWidget {
  const CountTab({
    super.key,
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });
  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Sw.text : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? Colors.transparent : Sw.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: T.small.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: active ? Sw.bg : Sw.text2,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: T.meta.fig.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: active ? Sw.bg.withValues(alpha: 0.65) : Sw.text3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uppercase group label for lists (TODAY, EARLIER THIS WEEK).
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(text.toUpperCase(), style: T.caps),
  );
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 20,
    this.compact = false,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final h = compact ? 36.0 : 54.0;
    Widget b(IconData icon, VoidCallback? cb, String label) => Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: cb,
        // Pill-shaped, like the buttons beside it.
        customBorder: const StadiumBorder(),
        child: SizedBox(
          width: compact ? 34 : 44,
          height: h,
          child: Icon(icon, size: 18, color: cb == null ? Sw.text4 : Sw.text),
        ),
      ),
    );
    final removing = min == 0 && value == 1;
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: Sw.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Sw.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: compact ? 2 : 4),
          b(
            removing ? Icons.delete_outline_rounded : Icons.remove_rounded,
            value > min ? () => onChanged(value - 1) : null,
            'Decrease',
          ),
          SizedBox(
            width: compact ? 22 : 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: T.label.fig,
            ),
          ),
          b(
            Icons.add_rounded,
            value < max ? () => onChanged(value + 1) : null,
            'Increase',
          ),
          SizedBox(width: compact ? 2 : 4),
        ],
      ),
    );
  }
}

class RatingTag extends StatelessWidget {
  const RatingTag(this.rating, {super.key, this.count});
  final double rating;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 15, color: Sw.star),
        const SizedBox(width: 3),
        Text(
          rating == 0 ? 'New' : rating.toStringAsFixed(1),
          style: T.small.medium.tint(Sw.text).fig,
        ),
        if (count != null && rating > 0) Text(' ($count)', style: T.meta.fig),
      ],
    );
  }
}

/// Swivt's signature: a thin route with a dot that marks how far an order
/// has come. Used only where something is moving towards the customer.
class RouteMark extends StatelessWidget {
  const RouteMark({
    super.key,
    required this.progress,
    this.width = 28,
    this.thickness = 2,
    this.from,
    this.duration = Sw.slow,
  });

  final double progress;
  final double width;
  final double thickness;

  /// Animate from this value on first build.
  final double? from;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: from ?? progress, end: progress.clamp(0, 1)),
      duration: duration,
      curve: Sw.ease,
      builder: (_, v, _) => SizedBox(
        width: width,
        height: 10,
        child: CustomPaint(painter: _RouteMarkPainter(v, thickness)),
      ),
    );
  }
}

class _RouteMarkPainter extends CustomPainter {
  _RouteMarkPainter(this.p, this.t);
  final double p;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final r = t + 1.5;
    final start = r;
    final end = size.width - r;
    final x = start + (end - start) * p;
    final track = Paint()
      ..color = Sw.surface3
      ..strokeWidth = t
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(start, y), Offset(end, y), track);
    canvas.drawLine(Offset(start, y), Offset(x, y), track..color = Sw.accent);
    canvas.drawCircle(
      Offset(end, y),
      r - 0.5,
      Paint()
        ..color = Sw.text3
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(Offset(x, y), r, Paint()..color = Sw.accent);
  }

  @override
  bool shouldRepaint(_RouteMarkPainter old) => old.p != p || old.t != t;
}

enum PillTone { live, done, bad, neutral }

class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    super.key,
    this.progress = 0,
    this.tone = PillTone.live,
  });
  final String label;
  final double progress;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final dot = switch (tone) {
      PillTone.done => Sw.success,
      PillTone.bad => Sw.danger,
      _ => Sw.text3,
    };
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Sw.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Sw.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tone == PillTone.live)
            RouteMark(progress: progress, width: 22)
          else
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
          const SizedBox(width: 8),
          Text(label, style: T.meta.medium.tint(Sw.text)),
        ],
      ),
    );
  }
}

/// Standard empty state: one icon in a soft halo, a title, a line of help
/// and an optional next step. Enters once, never loops.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Sw.slow,
      curve: Sw.ease,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: Sw.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: Sw.accentInk),
            ),
            const SizedBox(height: 20),
            Text(title, style: T.heading, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(body, style: T.body, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// One short fade and rise on first build, staggered by [index].
class FadeRise extends StatefulWidget {
  const FadeRise({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  State<FadeRise> createState() => _FadeRiseState();
}

class _FadeRiseState extends State<FadeRise>
    with SingleTickerProviderStateMixin {
  // Timing from evens' AppearItem: quick, with a short stagger capped so a
  // long list still settles fast.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(Duration(milliseconds: 55 * widget.index.clamp(0, 8)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        // Less motion asked for: a fade in place, no rise.
        final travel = MediaQuery.disableAnimationsOf(context) ? 0.0 : 16.0;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, travel * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

class SwField extends StatelessWidget {
  const SwField({
    super.key,
    this.controller,
    this.hint,
    this.icon,
    this.prefix,
    this.suffix,
    this.keyboardType,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.focusNode,
    this.errorText,
    this.textInputAction,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.readOnly = false,
    this.obscureText = false,
    this.onTap,
  });

  final TextEditingController? controller;
  final String? hint;
  final IconData? icon;
  final Widget? prefix;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? errorText;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final bool readOnly;
  final bool obscureText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Sw.rControl),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      keyboardType: keyboardType,
      maxLines: maxLines,
      minLines: 1,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      readOnly: readOnly,
      obscureText: obscureText,
      autocorrect: !obscureText,
      enableSuggestions: !obscureText,
      onTap: onTap,
      style: T.body.tint(Sw.text),
      decoration: InputDecoration(
        filled: true,
        fillColor: Sw.surface2,
        hintText: hint,
        hintStyle: T.body.tint(Sw.text3),
        prefixIcon: icon != null
            ? Icon(icon, size: 18, color: Sw.text3)
            : prefix,
        suffixIcon: suffix,
        errorText: errorText,
        errorMaxLines: 3,
        errorStyle: T.meta.tint(Sw.danger),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: b(Colors.transparent),
        enabledBorder: b(Colors.transparent),
        focusedBorder: b(Sw.text),
        errorBorder: b(Sw.danger.withValues(alpha: 0.6)),
        focusedErrorBorder: b(Sw.danger),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(
    this.label,
    this.value, {
    super.key,
    this.strong = false,
    this.valueColor,
  });
  final String label;
  final String value;
  final bool strong;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final valueStyle = (strong ? T.label : T.small.tint(Sw.text)).fig;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: strong ? T.label : T.small)),
          Text(
            value,
            style: valueColor == null
                ? valueStyle
                : valueStyle.tint(valueColor!),
          ),
        ],
      ),
    );
  }
}

class Hairline extends StatelessWidget {
  const Hairline({super.key, this.vertical = 0});
  final double vertical;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: vertical),
    child: Container(height: 1, color: Sw.line),
  );
}

/// A round avatar: the [photo] when there is one, the initials otherwise.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 44, this.photo});
  final String name;
  final double size;

  /// A local image file, such as the user's cropped profile picture.
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final letters = Text(
      initials(name),
      style: T.label.copyWith(fontSize: size * 0.34, color: Sw.accentInk),
    );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Sw.accentSoft, shape: BoxShape.circle),
      child: photo == null
          ? letters
          : Image.file(
              File(photo!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              // Decoded at the size shown, not the full 720 px.
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => letters,
            ),
    );
  }
}

/// Two or three options in one control.
class SwSegment extends StatelessWidget {
  const SwSegment({
    super.key,
    required this.options,
    required this.index,
    required this.onChanged,
  });
  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Sw.surface1,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Sw.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: Sw.fast,
                  curve: Sw.ease,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? Sw.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    options[i],
                    style: T.small.fig.copyWith(
                      fontWeight: FontWeight.w600,
                      color: i == index ? Sw.onAccent : Sw.text2,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Radio or checkbox mark in the app's style.
class SelectMark extends StatelessWidget {
  const SelectMark({super.key, required this.selected, this.square = false});
  final bool selected;
  final bool square;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Sw.fast,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: selected ? Sw.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(square ? 6 : 11),
        border: Border.all(color: selected ? Sw.accent : Sw.text4, width: 1.5),
      ),
      child: selected
          ? Icon(
              square ? Icons.check_rounded : Icons.circle,
              size: square ? 16 : 8,
              color: Sw.onAccent,
            )
          : null,
    );
  }
}

/// Tappable row with a select mark, for radio and checkbox lists.
class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.square = false,
    this.leading,
    this.enabled = true,
  });
  final String title;
  final String? subtitle;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;
  final bool square;
  final IconData? leading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(Sw.rControl),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[
                Icon(leading, size: 20, color: Sw.text2),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: T.body.tint(Sw.text)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: T.meta),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                Text(trailing!, style: T.small.fig),
                const SizedBox(width: 12),
              ],
              SelectMark(selected: selected, square: square),
            ],
          ),
        ),
      ),
    );
  }
}

Future<R?> showSwSheet<R>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Sw.surface1,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Sw.rSheet)),
    ),
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Sw.surface3,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Flexible(child: builder(c)),
        ],
      ),
    ),
  );
}

/// Whether the verified tick shows beside restaurant names. Off for now;
/// the hygiene card on each restaurant page still says it was checked.
const showVerifiedBadge = false;

/// The toast on screen, if any; a new one replaces it.
OverlayEntry? _toast;

/// A short message that rises from the bottom, just above the nav pill or the
/// screen's own bottom button if it has one (see [ToastClear]). Tap it or
/// flick it down to dismiss it; it goes by itself after a few seconds.
/// Touches outside it pass straight through.
void toast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toast?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      onGone: () {
        if (_toast == entry) _toast = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _toast = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.onGone});
  final String message;
  final VoidCallback onGone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 180),
  );
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _ToastClearState.changed.addListener(_moved);
    _in.forward();
    _timer = Timer(const Duration(milliseconds: 2800), _dismiss);
  }

  /// Another screen came to the front, or a bottom bar came or went.
  void _moved() {
    if (mounted) setState(() {});
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _in.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _ToastClearState.changed.removeListener(_moved);
    _timer?.cancel();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clear = _ToastClearState.height();
    final bottom = math.max(
      clear > 0 ? clear + 12 : MediaQuery.viewPaddingOf(context).bottom + 16,
      MediaQuery.viewInsetsOf(context).bottom + 12,
    );
    final curve = CurvedAnimation(parent: _in, curve: Curves.easeOutCubic);
    return AnimatedPositioned(
      duration: Sw.med,
      curve: Sw.ease,
      bottom: bottom,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.8),
          end: Offset.zero,
        ).animate(curve),
        child: FadeTransition(
          opacity: curve,
          child: Dismissible(
            key: const ValueKey('toast'),
            direction: DismissDirection.down,
            onDismissed: (_) {
              _leaving = true;
              _timer?.cancel();
              widget.onGone();
            },
            child: Semantics(
              liveRegion: true,
              button: true,
              hint: 'Tap to dismiss',
              child: GestureDetector(
                onTap: _dismiss,
                child: Material(
                  color: Sw.surface2,
                  elevation: 8,
                  shadowColor: Colors.black54,
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.message,
                            style: T.small.copyWith(
                              color: Sw.text,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.close_rounded, size: 18, color: Sw.text3),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks something pinned to the bottom of a screen, so a [toast] sits above
/// it instead of over it.
class ToastClear extends StatefulWidget {
  const ToastClear({super.key, required this.child});
  final Widget child;

  @override
  State<ToastClear> createState() => _ToastClearState();
}

class _ToastClearState extends State<ToastClear> {
  static final _all = <_ToastClearState>{};
  static final changed = ValueNotifier(0);

  /// From the bottom of the screen to the top of the highest pinned thing on
  /// the screen in front; 0 if it has none.
  static double height() {
    var most = 0.0;
    for (final s in _all) {
      if (!s.mounted || !s._inFront) continue;
      final box = s.context.findRenderObject() as RenderBox?;
      // Measured within the screen, so a page transition doesn't skew it.
      final screen =
          s.context
                  .findRootAncestorStateOfType<ScaffoldState>()
                  ?.context
                  .findRenderObject()
              as RenderBox?;
      if (box == null || screen == null || !box.hasSize || !screen.hasSize) {
        continue;
      }
      final top = box.localToGlobal(Offset.zero, ancestor: screen).dy;
      most = math.max(most, screen.size.height - top);
    }
    return most;
  }

  bool _inFront = true;

  static void _tell() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => changed.value++);

  @override
  void initState() {
    super.initState();
    _all.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inFront = ModalRoute.of(context)?.isCurrent ?? true;
    _tell();
  }

  @override
  void dispose() {
    _all.remove(this);
    _tell();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The evens confirm sheet: handle, centred title and body, then a narrow
/// Cancel next to a wide action (flex 5 : 9).
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool danger = false,
  IconData? icon,
}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Sw.surface1,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Sw.surface3,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: T.title.copyWith(letterSpacing: -0.6),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: T.body.copyWith(fontSize: 14, height: 1.45),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: SwButton(
                    cancelLabel,
                    kind: BtnKind.secondary,
                    onPressed: () => Navigator.pop(c, false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 9,
                  child: SwButton(
                    confirmLabel,
                    icon: icon,
                    kind: danger ? BtnKind.danger : BtnKind.primary,
                    onPressed: () => Navigator.pop(c, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return r ?? false;
}

/// A tab page as evens builds them: the content scrolls under a header that
/// is clear at rest and turns frosted, with a hairline, once content passes
/// beneath it.
class FrostPage extends StatefulWidget {
  const FrostPage({
    super.key,
    required this.header,
    required this.children,
    this.bottom = 130,
    this.gap = 0,
  });

  /// The header row (44 high): title, icon buttons.
  final Widget header;
  final List<Widget> children;
  final double bottom;

  /// Extra space between the header and the first child.
  final double gap;

  @override
  State<FrostPage> createState() => _FrostPageState();
}

class _FrostPageState extends State<FrostPage> {
  bool _scrolled = false;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        _ScrollWatch(
          onChanged: (on) => setState(() => _scrolled = on),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              Sw.pad,
              top + 66 + widget.gap,
              Sw.pad,
              widget.bottom,
            ),
            children: widget.children,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: FrostBar(
            on: _scrolled,
            child: Padding(
              padding: EdgeInsets.fromLTRB(Sw.pad, top + 10, Sw.pad, 10),
              child: SizedBox(height: 44, child: widget.header),
            ),
          ),
        ),
      ],
    );
  }
}

/// The surface of every top bar: clear at rest, and frosted glass with a
/// hairline once content passes beneath it.
class FrostBar extends StatelessWidget {
  const FrostBar({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Rounded at the bottom, like the nav pill, once it turns solid.
    const radius = BorderRadius.vertical(bottom: Radius.circular(Sw.rBar));
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: on ? 18 : 0, sigmaY: on ? 18 : 0),
        child: AnimatedContainer(
          duration: Sw.fast,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: Sw.bg.withValues(alpha: on ? 0.6 : 0),
            borderRadius: radius,
            border: Border.all(
              color: on ? Sw.line : Colors.transparent,
              width: 0.6,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Says when the vertical list inside it has content above its top edge.
class _ScrollWatch extends StatefulWidget {
  const _ScrollWatch({required this.onChanged, required this.child});
  final ValueChanged<bool> onChanged;
  final Widget child;

  @override
  State<_ScrollWatch> createState() => _ScrollWatchState();
}

class _ScrollWatchState extends State<_ScrollWatch> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (n) {
      final m = switch (n) {
        ScrollNotification(:final metrics, :final depth) when depth == 0 =>
          metrics,
        ScrollMetricsNotification(:final metrics, :final depth)
            when depth == 0 =>
          metrics,
        _ => null,
      };
      if (m == null || m.axis != Axis.vertical) return false;
      // A chat is laid out from the bottom, so its top is the far end.
      final on =
          (m.axisDirection == AxisDirection.up ? m.extentAfter : m.pixels) > 4;
      if (on != _on) {
        _on = on;
        widget.onChanged(on);
      }
      return false;
    },
    child: widget.child,
  );
}

/// The body of a pushed screen: its content scrolls under a frosted [bar].
/// [builder] gets the height to leave at the top of the content. Anything in
/// [below] stays fixed under the bar, on the same glass.
class BarPage extends StatefulWidget {
  const BarPage({
    super.key,
    required this.bar,
    this.below = const [],
    required this.builder,
  });
  final TopBar bar;
  final List<Widget> below;
  final Widget Function(BuildContext context, double top) builder;

  @override
  State<BarPage> createState() => _BarPageState();
}

class _BarPageState extends State<BarPage> {
  bool _scrolled = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    // The screen's own Scaffold already makes room for the keyboard.
    resizeToAvoidBottomInset: false,
    extendBodyBehindAppBar: true,
    // Takes the height it needs, up to this; the body is told the real one.
    appBar: PreferredSize(
      preferredSize: const Size.fromHeight(400),
      child: FrostBar(
        on: _scrolled,
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [widget.bar, ...widget.below],
          ),
        ),
      ),
    ),
    body: _ScrollWatch(
      onChanged: (on) => setState(() => _scrolled = on),
      child: Builder(
        builder: (c) => widget.builder(c, MediaQuery.paddingOf(c).top),
      ),
    ),
  );
}

/// Primary action pinned to the bottom of a pushed screen. Use inside a Stack.
class BottomCta extends StatelessWidget {
  const BottomCta({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: Container(
      padding: EdgeInsets.fromLTRB(
        Sw.pad,
        28,
        Sw.pad,
        14 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Sw.bg, Sw.bg.withValues(alpha: 0)],
          stops: const [0.7, 1],
        ),
      ),
      child: ToastClear(child: child),
    ),
  );
}

/// Pushes a screen with the platform transition.
Future<R?> go<R>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<R>(MaterialPageRoute(builder: (_) => screen));

Route<R> fadeRoute<R>(Widget screen) => PageRouteBuilder<R>(
  transitionDuration: Sw.slow,
  pageBuilder: (_, _, _) => screen,
  transitionsBuilder: (_, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Sw.ease),
    child: child,
  ),
);
