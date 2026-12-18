import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../data/trip.dart';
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
      OrderStatus.onTheWay when o.isDelivery =>
        'Arrives around ${clock(DateTime.now().add(Duration(minutes: minutesLeft(o) ?? 0)))}',
      _ =>
        o.isDelivery
            ? 'Arrives around ${clock(o.etaAt)}'
            : 'Ready around ${clock(o.etaAt)}',
    };

    if (showMap) return _tracking(context, o, sub);

    return Scaffold(
      body: Stack(
        children: [
          BarPage(
            bar: TopBar(o.id, subtitle: r.name),
            builder: (_, top) => ListView(
              padding: EdgeInsets.only(top: top),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      _StatusCard(o, sub: sub),
                      if (o.awaitingHandover) ...[
                        const SizedBox(height: 16),
                        HandoverCard(o),
                      ],
                      if (o.rider != null && o.status.active) ...[
                        const SizedBox(height: 16),
                        _RiderCard(o),
                      ],
                      ..._tail(context, o),
                      SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 32,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Keeps scrolled text from running under the status bar.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: ColoredBox(color: Sw.bg),
          ),
        ],
      ),
    );
  }

  /// Live tracking: the map fills the screen, with the trip's state floating
  /// over it and everything else in a sheet that pulls up.
  Widget _tracking(BuildContext context, Order o, String sub) {
    final r = o.restaurant;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final h = MediaQuery.sizeOf(context).height;
    final riderMoving =
        o.status == OrderStatus.onTheWay || o.status == OrderStatus.arrived;
    const sheetAt = 0.5;
    final actionsH = 76 + bottom;
    final codeTime =
        o.status == OrderStatus.onTheWay || o.status == OrderStatus.arrived;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: MapArt(
              progress: riderMoving ? o.riderProgress : 0,
              home: o.address?.at,
              topInset: top + 130,
              bottomInset: h * sheetAt - 24,
            ),
          ),
          // A wash of the page colour so the title reads over any map.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top + 64,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Sw.bg.withValues(alpha: 0.95),
                      Sw.bg.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Back, what this is, and the order it's for.
          Positioned(
            top: top + 8,
            left: 16,
            right: 16,
            child: Row(
              children: [
                const _MapButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text('Live tracking', style: T.label),
                      Text(
                        '${o.id} · ${r.name}',
                        style: T.meta.fig,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
          ),
          Positioned(top: top + 66, left: 16, child: _EtaPill(o)),
          DraggableScrollableSheet(
            initialChildSize: sheetAt,
            minChildSize: 0.32,
            maxChildSize: 0.94,
            snap: true,
            snapSizes: const [sheetAt],
            builder: (context, scroll) => DecoratedBox(
              decoration: BoxDecoration(
                color: Sw.bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(Sw.rSheet),
                ),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 24),
                ],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(Sw.pad, 10, Sw.pad, actionsH + 16),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Sw.lineStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (o.rider != null) ...[
                    _RiderCard(o, flat: true),
                    const SizedBox(height: 14),
                  ],
                  _StatusCard(o, sub: sub),
                  if (o.awaitingHandover) ...[
                    const SizedBox(height: 16),
                    HandoverCard(o),
                  ],
                  ..._tail(context, o),
                ],
              ),
            ),
          ),
          // Share and the next thing to do stay put over the sheet.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(Sw.pad, 12, Sw.pad, 12 + bottom),
              decoration: BoxDecoration(
                color: Sw.bg,
                border: Border(top: BorderSide(color: Sw.line)),
              ),
              child: ToastClear(
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SwButton(
                        'Share',
                        icon: Icons.ios_share_rounded,
                        kind: BtnKind.secondary,
                        compact: true,
                        onPressed: () => toast(
                          context,
                          'Sharing a live link comes in the full version',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: codeTime
                          ? SwButton(
                              'Delivery code',
                              icon: Icons.qr_code_2_rounded,
                              compact: true,
                              onPressed: () => showSwSheet(
                                context,
                                builder: (c) => Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    Sw.pad,
                                    20,
                                    Sw.pad,
                                    24,
                                  ),
                                  child: HandoverCard(o),
                                ),
                              ),
                            )
                          : SwButton(
                              'Message ${r.name}',
                              icon: Icons.chat_bubble_outline_rounded,
                              compact: true,
                              onPressed: () => go(
                                context,
                                ChatScreen(
                                  threadId: 'kitchen:${o.id}',
                                  title: r.name,
                                  subtitle: 'About ${o.id}',
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Everything below the status: rating, the timeline, the bill, where it
  /// goes, and what can still be done.
  List<Widget> _tail(BuildContext context, Order o) {
    final r = o.restaurant;
    return [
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
                      onPressed: () =>
                          go(context, RateScreen(orderId: o.id, initial: i)),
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
              SizedBox(width: 28, child: Text('${l.qty}×', style: T.small.fig)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.item.name, style: T.small.tint(Sw.text)),
                    if (l.detail.isNotEmpty) Text(l.detail, style: T.meta),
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
        if (o.riderNote.isNotEmpty) Text('"${o.riderNote}"', style: T.meta),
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
          o.reported ? 'Report another problem' : 'Report a problem',
          kind: BtnKind.quiet,
          onPressed: () => go(context, ReportScreen(orderId: o.id)),
        ),
    ];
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
  const _RiderCard(this.o, {this.flat = false});
  final Order o;

  /// Without the card around it, as the first row of the tracking sheet.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final rd = o.rider!;
    final row = Row(
      children: [
        Initials(rd.name, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rd.name, style: T.label),
              const SizedBox(height: 2),
              Row(
                children: [
                  Text('Your rider · ', style: T.meta),
                  Icon(Icons.star_rounded, size: 13, color: Sw.star),
                  Text(' ${rd.rating}', style: T.meta.fig.tint(Sw.text)),
                ],
              ),
              Text('${rd.vehicle} · ${rd.plate}', style: T.meta.fig),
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
    );
    return flat ? row : SwCard(child: row);
  }
}

/// The order's state on an orange card: what is happening, when it lands,
/// the time left, and a bar of how far along it is.
class _StatusCard extends StatelessWidget {
  const _StatusCard(this.o, {required this.sub});
  final Order o;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final live = o.status.active;
    final left = minutesLeft(o);
    final ink = live ? Sw.onAccent : Sw.text;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: live ? Sw.accent : Sw.surface1,
        borderRadius: BorderRadius.circular(Sw.rCard),
        border: live ? null : Border.all(color: Sw.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.headline, style: T.heading.tint(ink)),
                    const SizedBox(height: 3),
                    Text(
                      sub,
                      style: T.small.fig.tint(ink.withValues(alpha: 0.72)),
                    ),
                  ],
                ),
              ),
              if (left != null) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$left min', style: T.heading.fig.tint(ink)),
                    Text(
                      'remaining',
                      style: T.meta.tint(ink.withValues(alpha: 0.72)),
                    ),
                  ],
                ),
              ],
            ],
          ),
          if (live) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: o.progress),
                duration: const Duration(seconds: 1),
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  color: Sw.onAccent,
                  backgroundColor: Sw.onAccent.withValues(alpha: 0.16),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Riding time, by road, from the kitchen to [o]'s door: a guess from the
/// straight line until the rider sends real positions.
double _rideMinutes(Order o) {
  final t = tripFor(o.address?.at ?? homePin);
  return distanceKm(t.kitchen, t.home) * 1.35 / 22 * 60;
}

/// Minutes until the food arrives, or null once there is nothing to wait for.
int? minutesLeft(Order o) {
  if (!o.status.active || o.awaitingHandover) return null;
  if (o.status == OrderStatus.onTheWay && o.address != null) {
    return math.max(1, (_rideMinutes(o) * (1 - o.riderProgress)).ceil());
  }
  final m = o.etaAt.difference(DateTime.now()).inMinutes;
  return m > 0 ? m : null;
}

/// The one thing people open tracking for, floating at the top of the map.
class _EtaPill extends StatelessWidget {
  const _EtaPill(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final left = minutesLeft(o);
    final (title, detail) = switch (o.status) {
      OrderStatus.onTheWay when o.address != null => (
        'Arriving in ${left ?? 1} min',
        '${o.riderFirst} is ${_kmLeft(o)} away',
      ),
      OrderStatus.arrived => (
        '${o.riderFirst} is outside',
        'Have your delivery code ready',
      ),
      _ => ('Arrives around ${clock(o.etaAt)}', o.shortStatus),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
      decoration: BoxDecoration(
        color: Sw.surface1,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Sw.line),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: Sw.accent,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.near_me_rounded,
              size: 17,
              color: Sw.onAccent,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.label.fig.copyWith(fontSize: 14)),
              Text(detail, style: T.meta.fig),
            ],
          ),
        ],
      ),
    );
  }

  static String _kmLeft(Order o) {
    final t = tripFor(o.address?.at ?? homePin);
    final km = distanceKm(t.kitchen, t.home) * 1.35 * (1 - o.riderProgress);
    return km < 1
        ? '${(km * 1000 / 50).round() * 50} m'
        : '${km.toStringAsFixed(1)} km';
  }
}

/// A round button on a solid surface, readable over any part of the map.
class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.tooltip});
  final IconData icon;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Material(
    color: Sw.surface1,
    shape: CircleBorder(side: BorderSide(color: Sw.line)),
    elevation: 3,
    child: IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 18, color: Sw.text),
      onPressed: () => Navigator.maybePop(context),
    ),
  );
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

  /// Where or how a step happened, shown under its name.
  String _where(OrderStatus st) {
    final r = o.restaurant;
    return switch (st) {
      OrderStatus.placed =>
        '${o.itemCount} ${o.itemCount == 1 ? 'item' : 'items'} · ${mk(o.total)}',
      OrderStatus.confirmed => '${r.name} · ${r.area}',
      OrderStatus.preparing => '${r.name} kitchen',
      OrderStatus.ready => o.isDelivery ? 'Waiting for the rider' : r.address,
      OrderStatus.onTheWay =>
        o.rider == null
            ? 'On the road'
            : '${o.rider!.vehicle} · ${o.rider!.plate}',
      OrderStatus.arrived => o.address?.full ?? 'Your door',
      OrderStatus.delivered =>
        o.isDelivery ? (o.address?.full ?? 'Your door') : r.address,
      OrderStatus.cancelled => o.cancelReason ?? 'Cancelled',
    };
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
                // Done: a solid ring. Now: orange with a halo. To come: a
                // faint hollow ring.
                Container(
                  width: current ? 16 : 14,
                  height: current ? 16 : 14,
                  decoration: BoxDecoration(
                    color: done || current ? dotColor : Colors.transparent,
                    shape: BoxShape.circle,
                    border: current
                        ? Border.all(
                            color: Sw.accent.withValues(alpha: 0.3),
                            width: 4,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          )
                        : done
                        ? null
                        : Border.all(color: Sw.surface3, width: 2),
                  ),
                  child: done && !current && !bad
                      ? Center(
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Sw.bg,
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      : null,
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
                  const SizedBox(height: 1),
                  Text(
                    at != null ? '${_where(st)} · ${clock(at)}' : 'Pending',
                    style: T.meta.fig,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
