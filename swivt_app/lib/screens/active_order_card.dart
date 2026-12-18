import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'order_screen.dart';
import 'restaurant.dart' show KitchenLogo;

const _scooter = 'assets/brand/scooter.webp';

/// The card is the same warm colour in light and dark mode, so its ink is
/// fixed too.
const _ink = Color(0xFF1B1408);
const _ink2 = Color(0xB31B1408);

/// The live order on Home: who it's from, where it's got to and when it
/// arrives, with a scooter moving along the steps. Opens tracking.
class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    final steps = o.isDelivery
        ? const ['Confirmed', 'Preparing', 'On the way', 'Delivered']
        : const ['Confirmed', 'Preparing', 'Ready', 'Collected'];
    Widget fact(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: T.meta.tint(_ink2)),
        const SizedBox(height: 2),
        Text(
          value,
          style: T.label.fig.tint(_ink),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    return Semantics(
      button: true,
      label:
          '${o.restaurant.name}. ${o.headline}. '
          '${o.isDelivery ? 'Arrives' : 'Ready'} around ${clock(o.etaAt)}. '
          'Track order',
      excludeSemantics: true,
      child: PressScale(
        child: GestureDetector(
          onTap: () => go(context, OrderScreen(orderId: o.id)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Sw.rCard),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFFBE85), Color(0xFFFFE6A3)],
                ),
              ),
              child: Stack(
                children: [
                  // Runs off the edge, as if it's just riding past.
                  if (o.isDelivery)
                    Positioned(
                      right: -18,
                      top: 6,
                      child: Image.asset(_scooter, width: 120),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            right: o.isDelivery ? 96 : 0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  KitchenLogo(o.restaurant, size: 32, ring: 2),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      o.restaurant.name,
                                      style: T.title.tint(_ink),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Flexible(
                                    child: fact('Status', o.shortStatus),
                                  ),
                                  const SizedBox(width: 20),
                                  fact(
                                    o.isDelivery ? 'Arrival' : 'Pickup',
                                    clock(o.etaAt),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        OrderSteps(
                          count: steps.length,
                          at: stepPosition(o),
                          delivery: o.isDelivery,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far an order is along its four steps, from 0 (confirming) to 3
/// (delivered or collected). Between two steps it's part-way there.
double stepPosition(Order o) => switch (o.status) {
  OrderStatus.placed => 0,
  OrderStatus.confirmed => 0.5,
  OrderStatus.preparing => 1,
  OrderStatus.ready => o.isDelivery ? 1.5 : 2,
  OrderStatus.onTheWay => 2 + 0.6 * o.riderProgress.clamp(0, 1),
  OrderStatus.arrived => 2.7,
  OrderStatus.delivered => 3,
  OrderStatus.cancelled => 0,
};

/// Ticked steps joined by a dashed line, with a marker that rides from one
/// to the next.
class OrderSteps extends StatelessWidget {
  const OrderSteps({
    super.key,
    required this.count,
    required this.at,
    this.delivery = true,
  });
  final int count;
  final double at;
  final bool delivery;

  static const _marker = 28.0;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    // Starts where it is: only later moves are animated.
    tween: Tween(begin: at, end: at),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900),
    curve: Curves.easeInOutCubic,
    builder: (_, at, _) => SizedBox(
      height: _marker,
      width: double.infinity,
      child: CustomPaint(
        painter: _StepsPainter(count, at),
        child: Align(
          alignment: Alignment(2 * at / (count - 1) - 1, 0),
          child: Container(
            width: _marker,
            height: _marker,
            padding: const EdgeInsets.all(3.5),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x337A3E00),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: delivery
                ? Image.asset(_scooter)
                : const Icon(
                    Icons.shopping_bag_outlined,
                    size: 16,
                    color: _ink,
                  ),
          ),
        ),
      ),
    ),
  );
}

class _StepsPainter extends CustomPainter {
  const _StepsPainter(this.count, this.at);
  final int count;
  final double at;

  static const _done = Color(0xFFD9560B);
  static const _todo = Color(0x591B1408);

  @override
  void paint(Canvas canvas, Size size) {
    const r = 11.0;
    const inset = OrderSteps._marker / 2;
    final y = size.height / 2;
    final span = (size.width - inset * 2) / (count - 1);
    final line = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final here = inset + at * span;
    // Dashes between each pair of steps, stopping short of both.
    for (var i = 0; i < count - 1; i++) {
      final end = inset + (i + 1) * span - r - 5;
      for (var x = inset + i * span + r + 5; x + 4 <= end; x += 9) {
        line.color = x < here ? _done : _todo;
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), line);
      }
    }
    for (var i = 0; i < count; i++) {
      final c = Offset(inset + i * span, y);
      final done = i < at || at >= count - 1;
      canvas.drawCircle(c, r, Paint()..color = done ? _done : Colors.white70);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - 4.5, c.dy + 0.3)
          ..lineTo(c.dx - 1.3, c.dy + 3.4)
          ..lineTo(c.dx + 4.6, c.dy - 3.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = done ? Colors.white : _todo,
      );
    }
  }

  @override
  bool shouldRepaint(_StepsPainter old) => old.at != at || old.count != count;
}
