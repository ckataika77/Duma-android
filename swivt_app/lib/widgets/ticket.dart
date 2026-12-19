import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import 'ui.dart';

/// One promo code as a paper ticket, notched at both sides: what it gives,
/// its terms, and one thing to do with it.
class CouponTicket extends StatelessWidget {
  const CouponTicket(
    this.c, {
    super.key,
    required this.action,
    this.onTap,
    this.short = 0,
  });
  final Coupon c;

  /// The button's words; it is greyed out when [onTap] is null.
  final String action;
  final VoidCallback? onTap;

  /// How much more the cart needs before the code works.
  final int short;

  String get _headline => switch (c.type) {
    CouponType.percent => '${c.value}% off',
    CouponType.flat => '${mk(c.value)} off',
    CouponType.freeDelivery => 'Free delivery',
  };

  @override
  Widget build(BuildContext context) {
    final terms = c.expired
        ? 'Ended ${dayMonth(c.expires)}'
        : 'Use by ${dayMonth(c.expires)}';
    return Opacity(
      opacity: c.expired ? 0.5 : 1,
      child: Material(
        color: Sw.surface1,
        shape: TicketBorder(side: BorderSide(color: Sw.lineStrong)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 18, 24, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _headline,
                        style: T.title.fig.copyWith(fontSize: 26),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: T.small,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      c.code,
                      style: T.small.fig.copyWith(
                        color: Sw.accentInk,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      short > 0 && !c.expired
                          ? 'Add ${mk(short)} more to use'
                          : c.minSpend > 0
                          ? '$terms · over ${mk(c.minSpend)}'
                          : terms,
                      style: T.meta.fig,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                children: [
                  ExcludeSemantics(
                    child: Image.asset(
                      'assets/brand/scooter.webp',
                      width: 84,
                      cacheWidth: 252,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwButton(
                    action,
                    kind: BtnKind.secondary,
                    small: true,
                    expand: false,
                    onPressed: onTap,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded card with a half circle cut out of the middle of each side.
class TicketBorder extends OutlinedBorder {
  const TicketBorder({super.side});

  static const _notch = 12.0;

  Path _path(Rect r) => Path.combine(
    PathOperation.difference,
    Path()..addRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(Sw.rControl)),
    ),
    Path()
      ..addOval(Rect.fromCircle(center: r.centerLeft, radius: _notch))
      ..addOval(Rect.fromCircle(center: r.centerRight, radius: _notch)),
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  TicketBorder copyWith({BorderSide? side}) =>
      TicketBorder(side: side ?? this.side);

  @override
  ShapeBorder scale(double t) => TicketBorder(side: side.scale(t));
}
