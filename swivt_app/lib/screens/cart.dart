import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/ui.dart';
import 'checkout.dart';
import 'restaurant.dart';
import 'shell.dart';

/// Floating bar shown while the cart has items.
class CartBar extends StatelessWidget {
  const CartBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final r = s.cartRestaurant;
    if (r == null) return const SizedBox.shrink();
    return Material(
      color: Sw.accent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => go(context, const CartScreen()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Sw.onAccent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${s.cartCount}',
                  style: T.small.medium.tint(Sw.accent).fig,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('View cart', style: T.label.tint(Sw.onAccent)),
                    Text(
                      r.name,
                      style: T.meta.tint(Sw.onAccent.withValues(alpha: 0.7)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Text(mk(s.subtotal), style: T.label.tint(Sw.onAccent).fig),
            ],
          ),
        ),
      ),
    );
  }
}

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});
  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  late final _note = TextEditingController(text: context.act.kitchenNote);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final r = s.cartRestaurant;

    if (r == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const TopBar('Your cart'),
              Expanded(
                child: Center(
                  child: EmptyState(
                    icon: Icons.shopping_bag_outlined,
                    title: 'Your cart is empty',
                    body:
                        'Add dishes from a restaurant and they will show up here',
                    action: SwButton(
                      'Find food',
                      compact: true,
                      expand: false,
                      onPressed: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        ShellScreen.of(context)?.goTab(0);
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final short = r.minOrder - s.subtotal;
    final toFree = AppStore.freeDeliveryFrom - s.subtotal;
    final suggestions =
        itemsFor(r.id).where((m) => m.available && s.qtyOf(m.id) == 0).toList()
          ..sort((a, b) {
            final inCart = s.cart.map((l) => l.item.section).toSet();
            int score(MenuItem m) =>
                (inCart.contains(m.section) ? 0 : 2) + (m.popular ? 1 : 0);
            return score(b).compareTo(score(a));
          });
    final c = s.coupon;
    final d = s.discount(Fulfilment.delivery);

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar(
                  'Your cart',
                  subtitle: r.name,
                  trailing: TextButton(
                    onPressed: () async {
                      final ok = await confirmAction(
                        context,
                        title: 'Clear your cart?',
                        body: 'This removes everything from ${r.name}.',
                        confirmLabel: 'Clear cart',
                        danger: true,
                      );
                      if (ok && context.mounted) context.act.clearCart();
                    },
                    child: Text('Clear', style: T.small),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (i, l) in s.cart.indexed) ...[
                              if (i > 0) const Hairline(),
                              _LineRow(l),
                            ],
                            const Hairline(),
                            InkWell(
                              onTap: () =>
                                  go(context, RestaurantScreen(restaurant: r)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.add_rounded,
                                      size: 20,
                                      color: Sw.text2,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Add more from ${r.name}',
                                      style: T.label.regular,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SwCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    toFree > 0
                                        ? 'Add ${mk(toFree)} more for free delivery'
                                        : 'Free delivery on this order',
                                    style: T.small.tint(Sw.text).fig,
                                  ),
                                  const SizedBox(height: 10),
                                  RouteMark(
                                    progress:
                                        s.subtotal / AppStore.freeDeliveryFrom,
                                    width: double.infinity,
                                    thickness: 3,
                                  ),
                                ],
                              ),
                            ),
                            if (short > 0) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 16,
                                    color: Sw.danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${r.name} has a ${mk(r.minOrder)} minimum. Add ${mk(short)} more',
                                      style: T.meta.tint(Sw.danger).fig,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (suggestions.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        const SectionHeader('Often ordered with'),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 176,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Sw.pad,
                            ),
                            itemCount: suggestions.length.clamp(0, 6),
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (_, i) => _Suggestion(suggestions[i]),
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 28),
                            Row(
                              children: [
                                Icon(
                                  Icons.restaurant_outlined,
                                  size: 20,
                                  color: Sw.text2,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Include cutlery',
                                        style: T.label.regular,
                                      ),
                                      Text(
                                        'Leave it off if you have your own',
                                        style: T.meta,
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: s.cutlery,
                                  onChanged: context.act.setCutlery,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            SwField(
                              controller: _note,
                              hint: 'Note for the kitchen',
                              icon: Icons.edit_note_rounded,
                              onChanged: (v) => context.act.kitchenNote = v,
                            ),
                            const SizedBox(height: 16),
                            if (c == null)
                              SwCard(
                                onTap: () => go(context, const CouponsScreen()),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.local_offer_outlined,
                                      size: 20,
                                      color: Sw.text2,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'Add a promo code',
                                        style: T.label.regular,
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: Sw.text3,
                                    ),
                                  ],
                                ),
                              )
                            else
                              SwCard(
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.local_offer_outlined,
                                      size: 20,
                                      color: Sw.text2,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(c.code, style: T.label.fig),
                                          Text(
                                            d > 0
                                                ? 'You save ${mk(d)}'
                                                : c.type ==
                                                          CouponType
                                                              .freeDelivery &&
                                                      s.subtotal >= c.minSpend
                                                ? 'Free delivery applies at checkout'
                                                : 'Add ${mk(c.minSpend - s.subtotal)} more to use it',
                                            style: T.meta.fig,
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: context.act.removeCoupon,
                                      child: Text('Remove', style: T.small),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 28),
                            Text('Summary', style: T.heading),
                            const SizedBox(height: 8),
                            InfoRow('Subtotal', mk(s.subtotal)),
                            InfoRow(
                              'Delivery fee',
                              s.deliveryFee(Fulfilment.delivery) == 0
                                  ? 'Free'
                                  : mk(s.deliveryFee(Fulfilment.delivery)),
                            ),
                            InfoRow('Service fee', mk(AppStore.serviceFee)),
                            if (d > 0)
                              InfoRow(
                                'Promo ${c!.code}',
                                '-${mk(d)}',
                                valueColor: Sw.success,
                              ),
                            const Hairline(vertical: 6),
                            InfoRow(
                              'Total',
                              mk(s.total(Fulfilment.delivery)),
                              strong: true,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Pickup orders pay no delivery fee. You choose at checkout.',
                              style: T.meta,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          BottomCta(
            child: SwButton(
              short > 0 ? 'Add ${mk(short)} more to order' : 'Go to checkout',
              onPressed: short > 0
                  ? null
                  : () => go(context, const CheckoutScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow(this.l);
  final CartLine l;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlateArt(
            kind: l.item.kind,
            seed: l.item.seed,
            width: 56,
            height: 56,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.item.name, style: T.label),
                if (l.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(l.detail, style: T.meta),
                ],
                if (l.note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('"${l.note}"', style: T.meta),
                ],
                const SizedBox(height: 6),
                Text(mk(l.total), style: T.small.tint(Sw.text).fig),
              ],
            ),
          ),
          const SizedBox(width: 8),
          QtyStepper(
            value: l.qty,
            min: 0,
            compact: true,
            onChanged: (v) => context.act.setQty(l, v),
          ),
        ],
      ),
    );
  }
}

class _Suggestion extends StatelessWidget {
  const _Suggestion(this.m);
  final MenuItem m;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => openItemSheet(context, m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                PlateArt(kind: m.kind, seed: m.seed, height: 104, radius: 14),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Sw.bg.withValues(alpha: 0.75),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.add_rounded, size: 18, color: Sw.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              m.name,
              style: T.small.medium.tint(Sw.text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(mk(m.price), style: T.meta.fig),
          ],
        ),
      ),
    );
  }
}

class CouponsScreen extends StatefulWidget {
  const CouponsScreen({super.key});
  @override
  State<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends State<CouponsScreen> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _apply(String code) {
    final err = context.act.applyCoupon(code);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    toast(context, '${code.toUpperCase()} applied');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const TopBar('Promo codes'),
            Padding(
              padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SwField(
                      controller: _ctrl,
                      hint: 'Enter a code',
                      textCapitalization: TextCapitalization.characters,
                      errorText: _error,
                      onChanged: (_) => setState(() => _error = null),
                      onSubmitted: _apply,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 56,
                    child: SwButton(
                      'Apply',
                      expand: false,
                      onPressed: () => _apply(_ctrl.text),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(Sw.pad, 0, Sw.pad, 32),
                itemCount: s.coupons.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = s.coupons[i];
                  final short = c.minSpend - s.subtotal;
                  final status = c.expired
                      ? 'Ended ${dayMonth(c.expires)}'
                      : short > 0
                      ? 'Add ${mk(short)} more to use'
                      : 'Ready to use';
                  return Opacity(
                    opacity: c.expired ? 0.5 : 1,
                    child: SwCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(c.code, style: T.label.fig)),
                              Text(
                                status,
                                style: T.meta.fig.tint(
                                  !c.expired && short <= 0
                                      ? Sw.success
                                      : Sw.text3,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(c.title, style: T.small.tint(Sw.text)),
                          const SizedBox(height: 2),
                          Text(
                            'Minimum ${mk(c.minSpend)} · ends ${dayMonth(c.expires)}',
                            style: T.meta.fig,
                          ),
                          const SizedBox(height: 12),
                          SwButton(
                            'Use this code',
                            kind: BtnKind.secondary,
                            compact: true,
                            onPressed: c.expired ? null : () => _apply(c.code),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
