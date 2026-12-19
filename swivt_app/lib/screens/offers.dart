import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/ticket.dart';
import '../widgets/ui.dart';
import 'home_feed.dart';
import 'shell.dart';

/// The Offers tab: promo codes you can use now, dishes on discount, and
/// kitchens that deliver for free.
class OffersScreen extends StatelessWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final codes = s.coupons.where((c) => !c.expired).toList()
      ..sort((a, b) => a.expires.compareTo(b.expires));
    final deals =
        menu
            .where(
              (m) =>
                  m.dealPercent > 0 &&
                  m.available &&
                  restaurantById(m.restaurantId).open,
            )
            .toList()
          ..sort((a, b) => b.dealPercent.compareTo(a.dealPercent));
    final freeDelivery = restaurants.where((r) => r.deliveryFee == 0).toList();

    return FrostPage(
      bottom: shellBottomInset(context),
      header: Center(
        child: Text('Offers', style: T.heading.copyWith(letterSpacing: -0.35)),
      ),
      children: [
        const SizedBox(height: 8),
        if (codes.isEmpty && deals.isEmpty && freeDelivery.isEmpty)
          const EmptyState(
            icon: Icons.local_offer_outlined,
            title: 'No offers right now',
            body: 'Promo codes and discounts will show up here',
          ),
        if (codes.isNotEmpty) ...[
          Text('PROMO CODES', style: T.caps),
          const SizedBox(height: 12),
          for (final (i, c) in codes.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FadeRise(index: i, child: _ticket(context, c)),
            ),
        ],
        if (deals.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('DISHES ON DISCOUNT', style: T.caps),
          const SizedBox(height: 12),
          DishRow(deals, inset: 0),
        ],
        if (freeDelivery.isNotEmpty) ...[
          const SizedBox(height: 28),
          Text('FREE DELIVERY', style: T.caps),
          const SizedBox(height: 12),
          RestaurantGrid(freeDelivery, keyPrefix: 'offers_', inset: 0),
        ],
      ],
    );
  }
}

/// Copies the code while the cart is empty, and uses it once there is one.
Widget _ticket(BuildContext context, Coupon c) {
  final s = context.store;
  if (s.cart.isEmpty) {
    return CouponTicket(
      c,
      action: 'Copy',
      onTap: () {
        Clipboard.setData(ClipboardData(text: c.code));
        HapticFeedback.selectionClick();
        toast(context, '${c.code} copied. Use it at checkout');
      },
    );
  }
  final applied = s.coupon?.code == c.code;
  final short = c.minSpend - s.subtotal;
  return CouponTicket(
    c,
    action: applied ? 'Applied' : 'Use',
    short: short,
    onTap: applied || short > 0
        ? null
        : () {
            final err = context.act.applyCoupon(c.code);
            toast(context, err ?? '${c.code} applied to your cart');
          },
  );
}
