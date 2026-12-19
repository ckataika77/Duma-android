import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/ui.dart';
import 'entry.dart';
import 'home.dart';
import 'order_screen.dart';
import 'rate.dart';
import 'shell.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _seg = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final active = s.activeOrders;
    final past = s.pastOrders;
    final list = _seg == 0 ? active : past;
    final next = active.isEmpty ? null : active.first;

    return FrostPage(
      bottom: shellBottomInset(context),
      header: Center(
        child: Text('Orders', style: T.heading.copyWith(letterSpacing: -0.35)),
      ),
      children: !s.signedIn
          ? const [
              SignInPrompt(
                icon: Icons.receipt_long_outlined,
                title: 'Sign in to see your orders',
                body: 'Follow deliveries and order your favourites again',
              ),
            ]
          : [
              if (next != null) ...[
                const SizedBox(height: 8),
                FadeRise(child: _NextUpCard(next)),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _Tab(
                      label: 'Active',
                      count: active.length,
                      active: _seg == 0,
                      onTap: () => setState(() => _seg = 0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Tab(
                      label: 'Past',
                      count: past.length,
                      active: _seg == 1,
                      onTap: () => setState(() => _seg = 1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (list.isEmpty)
                EmptyState(
                  icon: _seg == 0
                      ? Icons.receipt_long_outlined
                      : Icons.history_rounded,
                  title: _seg == 0
                      ? 'No orders on the way'
                      : 'No past orders yet',
                  body: _seg == 0
                      ? 'Orders you place show up here while they are cooked and delivered'
                      : 'Delivered and cancelled orders are kept here so you can reorder',
                  action: SwButton(
                    'Find food',
                    compact: true,
                    expand: false,
                    onPressed: () => ShellScreen.of(context)?.goTab(0),
                  ),
                )
              else
                for (final (i, o) in list.indexed)
                  Padding(
                    key: ValueKey('$_seg-${o.id}'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FadeRise(
                      index: i,
                      child: _seg == 0 ? _ActiveTile(o) : _PastTile(o),
                    ),
                  ),
            ],
    );
  }
}

/// The live order, in the accent, as evens' "Next up" card.
class _NextUpCard extends StatelessWidget {
  const _NextUpCard(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final ink = Sw.onAccent;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(
        color: Sw.accent,
        child: InkWell(
          onTap: () => go(context, OrderScreen(orderId: o.id)),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -30,
                top: -20,
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.isDelivery ? 'ON THE WAY' : 'FOR PICKUP',
                      style: T.caps.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: ink.withValues(alpha: 0.65),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      o.headline,
                      style: T.title.copyWith(color: ink, height: 1.1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      o.isDelivery
                          ? 'Arrives around ${clock(o.etaAt)}'
                          : 'Ready around ${clock(o.etaAt)}',
                      style: T.small.fig.tint(ink.withValues(alpha: 0.7)),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        PlateArt(
                          kind: o.lines.first.item.kind,
                          image: o.lines.first.item.image,
                          seed: o.lines.first.item.seed,
                          width: 32,
                          height: 32,
                          radius: 999,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                o.restaurant.name,
                                style: T.small.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                              Text(
                                o.id,
                                style: T.meta.fig.copyWith(
                                  fontSize: 11,
                                  color: ink.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Sw.bg.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Track order',
                            style: T.small.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Sw.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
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
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 42,
      alignment: Alignment.center,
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
              fontWeight: FontWeight.w600,
              color: active ? Sw.bg : Sw.text2,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: T.meta.fig.copyWith(
              fontWeight: FontWeight.w600,
              color: active ? Sw.bg.withValues(alpha: 0.6) : Sw.text3,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ActiveTile extends StatelessWidget {
  const _ActiveTile(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    return SwCard(
      onTap: () => go(context, OrderScreen(orderId: o.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlateArt(
                kind: o.lines.first.item.kind,
                image: o.lines.first.item.image,
                seed: o.lines.first.item.seed,
                width: 48,
                height: 48,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.restaurant.name, style: T.label),
                    const SizedBox(height: 2),
                    Text(
                      o.summary,
                      style: T.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              StatusPill(o.shortStatus, progress: o.progress),
              const Spacer(),
              Text(
                o.isDelivery
                    ? 'Arrives ${clock(o.etaAt)}'
                    : 'Ready ${clock(o.etaAt)}',
                style: T.small.fig,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PastTile extends StatelessWidget {
  const _PastTile(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final cancelled = o.status == OrderStatus.cancelled;
    return SwCard(
      onTap: () => go(context, OrderScreen(orderId: o.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlateArt(
                kind: o.lines.first.item.kind,
                image: o.lines.first.item.image,
                seed: o.lines.first.item.seed,
                width: 48,
                height: 48,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.restaurant.name, style: T.label),
                    const SizedBox(height: 2),
                    Text(
                      '${dayLabel(o.placedAt)} · ${o.itemCount} ${o.itemCount == 1 ? 'item' : 'items'} · ${mk(o.total)}',
                      style: T.meta.fig,
                    ),
                  ],
                ),
              ),
              StatusPill(
                o.shortStatus,
                tone: cancelled ? PillTone.bad : PillTone.done,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 5,
                child: SwButton(
                  'Reorder',
                  kind: BtnKind.secondary,
                  compact: true,
                  onPressed: () => reorderFlow(context, o),
                ),
              ),
              if (!cancelled && !o.rated) ...[
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: SwButton(
                    'Rate',
                    kind: BtnKind.secondary,
                    icon: Icons.star_outline_rounded,
                    compact: true,
                    onPressed: () => go(context, RateScreen(orderId: o.id)),
                  ),
                ),
              ] else if (o.rated) ...[
                const SizedBox(width: 16),
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= o.foodRating!
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 16,
                        color: i <= o.foodRating! ? Sw.star : Sw.text4,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
