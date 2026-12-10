import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/map.dart';
import '../widgets/ui.dart';
import 'chat.dart';
import 'home.dart';
import 'rate.dart';
import 'shell.dart';

class OrderPlacedScreen extends StatelessWidget {
  const OrderPlacedScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final o = context.store.orderById(orderId);
    final r = o.restaurant;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(flex: 2),
              Row(
                children: [
                  Icon(Icons.storefront_outlined, size: 20, color: Sw.text2),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: RouteMark(
                      progress: 1,
                      from: 0,
                      width: double.infinity,
                      thickness: 3,
                      duration: Duration(milliseconds: 1400),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    o.isDelivery
                        ? Icons.home_outlined
                        : Icons.shopping_bag_outlined,
                    size: 20,
                    color: Sw.text2,
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Text(
                o.scheduledFor == null ? 'Order placed' : 'Order scheduled',
                style: T.display,
              ),
              const SizedBox(height: 10),
              Text(
                o.scheduledFor != null
                    ? '${r.name} will have it ready for ${dayLabel(o.scheduledFor!).toLowerCase()} at ${clock(o.scheduledFor!)}.'
                    : '${r.name} has your order. We\'ll tell you as soon as they accept it.',
                style: T.body,
              ),
              const SizedBox(height: 24),
              SwCard(
                child: Column(
                  children: [
                    InfoRow('Order', o.id),
                    InfoRow(
                      'Paid with',
                      o.walletUsed == o.total ? 'DumaBuy wallet' : o.pay.label,
                    ),
                    InfoRow('Total', mk(o.total)),
                    if (o.isDelivery)
                      InfoRow('Delivery code', o.handoverCode, strong: true),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                o.isDelivery
                    ? 'Your rider scans your code or asks for it at the door'
                    : 'Show your code at the counter when you collect',
                style: T.meta,
              ),
              const Spacer(flex: 3),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: SwButton(
                      'Home',
                      kind: BtnKind.secondary,
                      onPressed: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        ShellScreen.of(context)?.goTab(0);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 9,
                    child: SwButton(
                      'Track order',
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => OrderScreen(orderId: o.id),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderScreen extends StatelessWidget {
  const OrderScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final o = s.orderById(orderId);
    final r = o.restaurant;
    final top = MediaQuery.paddingOf(context).top;
    final showMap = o.isDelivery && o.status.active && o.rider != null;
    final riderMoving =
        o.status == OrderStatus.onTheWay || o.status == OrderStatus.arrived;

    final sub = switch (o.status) {
      OrderStatus.cancelled =>
        o.refunded > 0
            ? '${mk(o.refunded)} went back to your DumaBuy wallet'
            : 'Nothing was charged',
      OrderStatus.delivered =>
        '${o.isDelivery ? 'Delivered' : 'Collected'} at ${clock(o.timeOf(OrderStatus.delivered) ?? o.placedAt)}, ${dayLabel(o.placedAt).toLowerCase()}',
      OrderStatus.arrived =>
        'Arrived at ${clock(o.timeOf(OrderStatus.arrived)!)}',
      OrderStatus.ready when !o.isDelivery =>
        'Ready since ${clock(o.timeOf(OrderStatus.ready)!)}',
      OrderStatus.confirmed when o.scheduledFor != null =>
        'The kitchen starts at ${clock(o.scheduledFor!.subtract(const Duration(minutes: 30)))}',
      _ =>
        o.isDelivery
            ? 'Arrives around ${clock(o.etaAt)}'
            : 'Ready around ${clock(o.etaAt)}',
    };

    return Scaffold(
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.zero,
            children: [
              if (showMap)
                SizedBox(
                  height: 300 + top,
                  child: Stack(
                    children: [
                      MapArt(
                        progress: riderMoving ? o.riderProgress : 0,
                        height: 300 + top,
                        home: o.address?.at,
                      ),
                      Positioned(
                        top: top + 8,
                        left: 16,
                        child: const BackChip(onImage: true),
                      ),
                      Positioned(
                        top: top + 14,
                        right: 16,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Sw.bg.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: Sw.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text('Live', style: T.meta.medium.tint(Sw.text)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Padding(
                  padding: EdgeInsets.only(top: top),
                  child: TopBar(o.id, subtitle: r.name),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: showMap ? 20 : 8),
                    if (showMap) ...[
                      Text('${o.id} · ${r.name}', style: T.meta.fig),
                      const SizedBox(height: 4),
                    ],
                    Text(o.headline, style: T.title),
                    const SizedBox(height: 6),
                    Text(sub, style: T.small.fig),
                    if (o.status.active) ...[
                      const SizedBox(height: 16),
                      RouteMark(
                        progress: o.progress,
                        width: double.infinity,
                        thickness: 3,
                      ),
                    ],
                    if (o.awaitingHandover) ...[
                      const SizedBox(height: 20),
                      HandoverCard(o),
                    ] else if (o.status == OrderStatus.onTheWay) ...[
                      const SizedBox(height: 16),
                      SwCard(
                        child: Row(
                          children: [
                            Icon(
                              Icons.qr_code_2_rounded,
                              size: 22,
                              color: Sw.text2,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Your delivery code',
                                style: T.small.tint(Sw.text),
                              ),
                            ),
                            Text(
                              o.handoverCode.split('').join(' '),
                              style: T.heading.fig,
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (o.rider != null && o.status.active) ...[
                      const SizedBox(height: 16),
                      _RiderCard(o),
                    ],
                    if (o.status == OrderStatus.delivered && !o.rated) ...[
                      const SizedBox(height: 16),
                      SwCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('How was ${r.name}?', style: T.label),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 1; i <= 5; i++)
                                  IconButton(
                                    tooltip: '$i stars',
                                    icon: Icon(
                                      Icons.star_outline_rounded,
                                      size: 32,
                                      color: Sw.text3,
                                    ),
                                    onPressed: () => go(
                                      context,
                                      RateScreen(orderId: o.id, initial: i),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    Text('Progress', style: T.heading),
                    const SizedBox(height: 14),
                    _Timeline(o),
                    const SizedBox(height: 28),
                    Text('Your order', style: T.heading),
                    const SizedBox(height: 8),
                    for (final l in o.lines)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text('${l.qty}×', style: T.small.fig),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.item.name,
                                    style: T.small.tint(Sw.text),
                                  ),
                                  if (l.detail.isNotEmpty)
                                    Text(l.detail, style: T.meta),
                                ],
                              ),
                            ),
                            Text(mk(l.total), style: T.small.fig),
                          ],
                        ),
                      ),
                    const Hairline(vertical: 8),
                    InfoRow('Subtotal', mk(o.subtotal)),
                    if (o.isDelivery)
                      InfoRow(
                        'Delivery fee',
                        o.deliveryFee == 0 ? 'Free' : mk(o.deliveryFee),
                      ),
                    InfoRow('Service fee', mk(o.serviceFee)),
                    if (o.discount > 0)
                      InfoRow(
                        'Promo ${o.couponCode ?? ''}',
                        '-${mk(o.discount)}',
                        valueColor: Sw.success,
                      ),
                    const Hairline(vertical: 6),
                    InfoRow('Total', mk(o.total), strong: true),
                    InfoRow(
                      'Paid with',
                      o.walletUsed == 0
                          ? o.pay.label
                          : o.walletUsed == o.total
                          ? 'DumaBuy wallet'
                          : 'Wallet ${mk(o.walletUsed)} + ${o.pay.label}',
                    ),
                    if (o.scheduledFor != null && o.repeat != 'Once')
                      InfoRow('Repeats', o.repeat),
                    if (o.isDelivery && o.address != null) ...[
                      const SizedBox(height: 20),
                      Text('Delivering to', style: T.heading),
                      const SizedBox(height: 8),
                      Text(o.address!.full, style: T.small.tint(Sw.text)),
                      if (o.riderNote.isNotEmpty)
                        Text('"${o.riderNote}"', style: T.meta),
                    ],
                    const SizedBox(height: 28),
                    if (o.status.cancellable) ...[
                      SwButton(
                        'Cancel order',
                        kind: BtnKind.danger,
                        onPressed: () => _cancel(context, o),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (o.status.active) ...[
                      SwButton(
                        'Message ${r.name}',
                        kind: BtnKind.secondary,
                        icon: Icons.chat_bubble_outline_rounded,
                        onPressed: () => go(
                          context,
                          ChatScreen(
                            threadId: 'kitchen:${o.id}',
                            title: r.name,
                            subtitle: 'About ${o.id}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!o.status.active) ...[
                      SwButton(
                        'Reorder',
                        kind: BtnKind.secondary,
                        icon: Icons.replay_rounded,
                        onPressed: () => reorderFlow(context, o),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (o.status != OrderStatus.cancelled &&
                        o.status.index >= OrderStatus.preparing.index)
                      SwButton(
                        o.reported
                            ? 'Report another problem'
                            : 'Report a problem',
                        kind: BtnKind.quiet,
                        onPressed: () =>
                            go(context, ReportScreen(orderId: o.id)),
                      ),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 32),
                  ],
                ),
              ),
            ],
          ),
          // Keeps scrolled text from running under the status bar.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: ColoredBox(color: showMap ? Colors.transparent : Sw.bg),
          ),
        ],
      ),
    );
  }

  Future<void> _cancel(BuildContext context, Order o) async {
    const reasons = [
      'I ordered by mistake',
      'It\'s taking too long',
      'I want to change my order',
      'Something else',
    ];
    final reason = await showSwSheet<String>(
      context,
      builder: (c) {
        var pick = reasons.first;
        return StatefulBuilder(
          builder: (c, set) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cancel this order?', style: T.heading),
                  const SizedBox(height: 4),
                  Text(
                    o.pay == PayMethod.cash && o.walletUsed == 0
                        ? 'Nothing has been charged.'
                        : 'You get ${mk(o.pay == PayMethod.cash ? o.walletUsed : o.total)} back in your DumaBuy wallet straight away.',
                    style: T.small.fig,
                  ),
                  const SizedBox(height: 12),
                  for (final r in reasons)
                    OptionRow(
                      title: r,
                      selected: pick == r,
                      onTap: () => set(() => pick = r),
                    ),
                  const SizedBox(height: 16),
                  SwButton(
                    'Cancel order',
                    kind: BtnKind.danger,
                    onPressed: () => Navigator.pop(c, pick),
                  ),
                  const SizedBox(height: 8),
                  SwButton(
                    'Keep my order',
                    kind: BtnKind.quiet,
                    onPressed: () => Navigator.pop(c),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (reason == null || !context.mounted) return;
    final err = context.act.cancelOrder(o, reason);
    toast(context, err ?? 'Order cancelled');
  }
}

class HandoverCard extends StatelessWidget {
  const HandoverCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    return SwCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            o.isDelivery
                ? 'Show this to ${o.riderFirst}'
                : 'Show this at the counter',
            style: T.heading,
          ),
          const SizedBox(height: 4),
          Text(
            o.isDelivery
                ? 'They scan it to finish the delivery'
                : 'Staff scan it to hand over your order',
            style: T.meta,
          ),
          const SizedBox(height: 20),
          QrArt('${o.id}:${o.handoverCode}', size: 188),
          const SizedBox(height: 16),
          Text(o.handoverCode.split('').join(' '), style: T.display.fig),
          const SizedBox(height: 4),
          Text('Or read out the 4-digit code', style: T.meta),
          const SizedBox(height: 20),
          SwButton(
            'Demo: simulate the scan',
            kind: BtnKind.secondary,
            compact: true,
            icon: Icons.qr_code_scanner_rounded,
            onPressed: () {
              final ok = context.act.confirmHandover(o, o.handoverCode);
              if (ok) toast(context, 'Code accepted. Enjoy your food');
            },
          ),
        ],
      ),
    );
  }
}

class _RiderCard extends StatelessWidget {
  const _RiderCard(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final rd = o.rider!;
    return SwCard(
      child: Row(
        children: [
          Initials(rd.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rd.name, style: T.label),
                const SizedBox(height: 2),
                Text(
                  '${rd.vehicle} · ${rd.plate} · ${rd.rating} rating',
                  style: T.meta.fig,
                ),
              ],
            ),
          ),
          RoundIcon(
            Icons.chat_bubble_outline_rounded,
            tooltip: 'Message rider',
            onTap: () => go(
              context,
              ChatScreen(
                threadId: 'rider:${o.id}',
                title: rd.name,
                subtitle: 'Your rider · ${o.id}',
                quickReplies: const [
                  'I\'m at the gate',
                  'Please call when outside',
                  'Leave it with the guard',
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          RoundIcon(
            Icons.call_outlined,
            tooltip: 'Call rider',
            onTap: () {
              showSwSheet(
                context,
                builder: (c) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Call ${rd.first}', style: T.heading),
                        const SizedBox(height: 4),
                        Text(
                          'Calls go through a DumaBuy number, so neither of you sees the other\'s real number',
                          style: T.small,
                        ),
                        const SizedBox(height: 20),
                        SwButton(
                          'Call ${rd.first}',
                          icon: Icons.call_rounded,
                          onPressed: () {
                            Navigator.pop(c);
                            toast(
                              context,
                              'Calling opens your phone app in the full version',
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final steps = o.status == OrderStatus.cancelled
        ? [...o.events.map((e) => e.status)]
        : o.steps;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _step(
            steps[i],
            last: i == steps.length - 1,
            nextDone: i + 1 < steps.length && o.timeOf(steps[i + 1]) != null,
          ),
      ],
    );
  }

  Widget _step(OrderStatus st, {required bool last, required bool nextDone}) {
    final at = o.timeOf(st);
    final done = at != null;
    final current = st == o.status && o.status.active;
    final bad = st == OrderStatus.cancelled;
    final dotColor = bad
        ? Sw.danger
        : current
        ? Sw.accent
        : done
        ? Sw.text
        : Sw.surface3;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: current ? 12 : 10,
                  height: current ? 12 : 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: current
                        ? Border.all(
                            color: Sw.accent.withValues(alpha: 0.3),
                            width: 3,
                          )
                        : null,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: nextDone ? Sw.text3 : Sw.surface3,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.stepLabel(st),
                    style: current
                        ? T.heading
                        : T.label.regular.tint(done ? Sw.text : Sw.text3),
                  ),
                  if (at != null) Text(clock(at), style: T.meta.fig),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
