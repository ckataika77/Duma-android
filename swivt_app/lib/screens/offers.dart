import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/pop_food.dart';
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
              child: FadeRise(
                index: i,
                child: _CodeTicket(c, index: i),
              ),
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

/// One promo code, cut like a ticket: the code on the left, the terms and
/// what to do with it on the right.
class _CodeTicket extends StatelessWidget {
  const _CodeTicket(this.c, {required this.index});
  final Coupon c;
  final int index;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final applied = s.coupon?.code == c.code;
    final short = c.minSpend - s.subtotal;
    final days = c.expires.difference(DateTime.now()).inDays;
    final ends = days <= 0
        ? 'Ends today'
        : days == 1
        ? 'Ends tomorrow'
        : 'Ends ${dayMonth(c.expires)}';

    void copy() {
      Clipboard.setData(ClipboardData(text: c.code));
      HapticFeedback.selectionClick();
      toast(context, '${c.code} copied. Use it at checkout');
    }

    void apply() {
      final err = context.act.applyCoupon(c.code);
      toast(context, err ?? '${c.code} applied to your cart');
    }

    // The card leaves headroom above it for the food to rise into, and
    // keeps its words clear of the food on the right.
    final card = SwCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: _foodWidth - 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    CodeCap(c.code),
                    Flexible(
                      child: Text(
                        ends,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.meta.fig,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(c.title, style: T.label),
                const SizedBox(height: 2),
                Text('On orders over ${mk(c.minSpend)}', style: T.meta.fig),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (s.cart.isEmpty)
            SwButton(
              'Copy code',
              icon: Icons.copy_rounded,
              kind: BtnKind.secondary,
              small: true,
              onPressed: copy,
            )
          else
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: SwButton(
                    'Copy code',
                    icon: Icons.copy_rounded,
                    kind: BtnKind.secondary,
                    small: true,
                    onPressed: copy,
                  ),
                ),
                Expanded(
                  child: applied
                      ? const SwButton(
                          'Applied',
                          icon: Icons.check_rounded,
                          kind: BtnKind.quiet,
                          small: true,
                        )
                      : SwButton(
                          short > 0 ? 'Add ${mk(short)} more' : 'Use in cart',
                          small: true,
                          onPressed: short > 0 ? null : apply,
                        ),
                ),
              ],
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: _foodRise),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          card,
          Positioned(
            top: -_foodRise,
            right: 4,
            width: _foodWidth,
            height: _foodWidth,
            child: PopFood(popFoodFor(null, index), phase: index * 0.37),
          ),
        ],
      ),
    );
  }
}

/// The food on a ticket: its size, and how far it rises above the card.
const _foodWidth = 112.0;
const _foodRise = 30.0;
