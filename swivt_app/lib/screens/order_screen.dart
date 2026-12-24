import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/orders.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/map.dart';
import '../widgets/repeat.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'restaurant.dart' show KitchenLogo;
import 'shell.dart';

/// The restaurant's logo, or its initials when it isn't in the list around
/// the chosen address.
class OrderLogo extends StatelessWidget {
  const OrderLogo(this.o, {super.key, this.size = 48});
  final Order o;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = context.store.placeOf(o);
    return r == null
        ? Initials(o.restaurant, size: size)
        : KitchenLogo(r, size: size, ring: 2);
  }
}

class OrderPlacedScreen extends StatelessWidget {
  const OrderPlacedScreen(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    final at = o.scheduledFor;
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
                at == null ? 'Order placed' : 'Order scheduled',
                style: T.display,
              ),
              const SizedBox(height: 10),
              Text(
                at == null
                    ? '${o.restaurant} has your order. You can follow it here as they work on it.'
                    : '${o.restaurant} has your order for ${timeLabel(at)}.',
                style: T.body,
              ),
              const SizedBox(height: 24),
              SwCard(
                child: Column(
                  children: [
                    InfoRow('Order', o.code),
                    InfoRow('To pay in cash', mk(o.total), strong: true),
                  ],
                ),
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
                      'Follow order',
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => OrderScreen(reference: o.reference),
                        ),
                      ),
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

/// One order: where it is, what is in it, and what can still be done.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.reference});
  final String reference;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      await context.act.readOrder(widget.reference);
      if (mounted && _error != null) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = context.store.orderBy(widget.reference);
    final d = o?.detail;
    final error = _error;
    if (o == null || d == null) {
      return Scaffold(
        body: BarPage(
          bar: TopBar(o?.code ?? 'Order', subtitle: o?.restaurant),
          builder: (_, top) => Center(
            child: error == null
                ? const CircularProgressIndicator(strokeWidth: 2)
                : EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: error is ApiException && error.status == 404
                        ? 'We can’t find this order'
                        : 'This order didn’t load',
                    body: apiErrorText(error),
                    action: SwButton(
                      'Try again',
                      compact: true,
                      expand: false,
                      onPressed: () {
                        setState(() => _error = null);
                        _read();
                      },
                    ),
                  ),
          ),
        ),
      );
    }
    final place = context.store.placeOf(o);
    final payment = d.payment;
    final note = _note(o, d);
    return Scaffold(
      body: Repeat(
        every: o.status == OrderStatus.awaitingPayment
            ? const Duration(seconds: 4)
            : o.active
            ? const Duration(seconds: 10)
            : o.refundOwed
            ? const Duration(seconds: 30)
            : null,
        read: _read,
        child: BarPage(
          bar: TopBar(o.code, subtitle: o.restaurant),
          builder: (_, top) => ListView(
            padding: EdgeInsets.fromLTRB(
              Sw.pad,
              top + 8,
              Sw.pad,
              MediaQuery.paddingOf(context).bottom + 32,
            ),
            children: [
              if (error != null) ...[
                Text(
                  'Not up to date. ${apiErrorText(error)}',
                  style: T.small.tint(Sw.danger),
                ),
                const SizedBox(height: 12),
              ],
              _StatusCard(o),
              if (note != null) ...[
                const SizedBox(height: 12),
                SwCard(
                  color: Sw.surface2,
                  child: Text(note, style: T.small.tint(Sw.text)),
                ),
              ],
              if (payment != null) ...[
                const SizedBox(height: 12),
                PaymentCard(o, payment),
              ],
              // The way from the kitchen to the door. Riders don't send where
              // they are yet, so none is drawn.
              if (o.isDelivery &&
                  o.active &&
                  d.at != null &&
                  place?.at != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Sw.rCard),
                  child: MapArt(
                    height: 180,
                    home: d.at,
                    kitchen: place!.at,
                    interactive: false,
                    topInset: 0,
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
              for (final l in d.lines)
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
                            Text(l.name, style: T.small.tint(Sw.text)),
                            if (l.detail.isNotEmpty)
                              Text(l.detail, style: T.meta),
                          ],
                        ),
                      ),
                      Text(mk(l.total), style: T.small.fig),
                    ],
                  ),
                ),
              if (d.note.isNotEmpty)
                Text('Your note: ${d.note}', style: T.meta),
              const Hairline(vertical: 8),
              InfoRow('Subtotal', mk(d.subtotal)),
              if (o.isDelivery)
                InfoRow(
                  'Delivery fee',
                  d.deliveryFee == 0 ? 'Free' : mk(d.deliveryFee),
                ),
              const Hairline(vertical: 6),
              InfoRow(
                d.online
                    ? 'Total'
                    : o.active
                    ? 'To pay in cash'
                    : 'Total, in cash',
                mk(o.total),
                strong: true,
              ),
              const SizedBox(height: 20),
              Text(
                o.isDelivery ? 'Delivering to' : 'Picking up from',
                style: T.heading,
              ),
              const SizedBox(height: 8),
              Text(
                !o.isDelivery
                    ? '${o.restaurant}, ${place?.address ?? o.branch}'
                    : d.address.isEmpty
                    ? 'Address removed'
                    : d.address,
                style: T.small.tint(Sw.text),
              ),
              if (d.instructions.isNotEmpty)
                Text(d.instructions, style: T.meta),
              if (place != null && place.phone.isNotEmpty) ...[
                const SizedBox(height: 8),
                InfoRow('Call ${o.restaurant}', place.phone),
              ],
              const SizedBox(height: 28),
              if (o.cancellable)
                SwButton(
                  'Cancel order',
                  kind: BtnKind.danger,
                  onPressed: () => _cancel(o),
                ),
              if (o.disputable) ...[
                SwButton(
                  'Disagree with the refund',
                  kind: BtnKind.secondary,
                  onPressed: () => _dispute(o),
                ),
                const SizedBox(height: 10),
              ],
              if (!o.active) ReorderButton(o),
            ],
          ),
        ),
      ),
    );
  }

  /// Why it ended the way it did.
  String? _note(Order o, OrderDetail d) {
    if (o.status == OrderStatus.deliveryFailed) {
      final why = switch (d.failure) {
        'customer_unreachable' =>
          'Nobody could reach you at the address or by phone.',
        'address_not_found' => 'The address couldn’t be found.',
        'customer_refused' => 'The order was turned down at the door.',
        'payment_not_collected' => 'The order wasn’t paid for at the door.',
        _ => 'Something went wrong on the way.',
      };
      return o.disputable
          ? '$why The restaurant decides within 48 hours what you get back.'
          : why;
    }
    final reason = d.reason;
    return reason == null || !o.status.failed
        ? null
        : '${d.byCustomer ? 'You wrote' : 'The restaurant wrote'}: $reason';
  }

  Future<void> _cancel(Order o) => _ask(
    title: 'Cancel this order?',
    body: o.detail?.payment?.status == 'paid'
        ? 'The restaurant hasn’t accepted it yet. What you paid goes back to the number you paid with.'
        : 'You can cancel until the restaurant accepts it.',
    hint: 'Reason (optional)',
    action: 'Cancel order',
    danger: true,
    done: 'Order cancelled',
    send: (reason) => context.act.cancelOrder(o, reason),
  );

  Future<void> _dispute(Order o) => _ask(
    title: 'Ask DumaBuy to look at it',
    body:
        'If the restaurant decided to give nothing back and you think that’s wrong, say why. You can do this once.',
    hint: 'What happened?',
    action: 'Send',
    needed: true,
    done: 'Sent to DumaBuy',
    send: (reason) => context.act.disputeRefund(o, reason),
  );

  Future<void> _ask({
    required String title,
    required String body,
    required String hint,
    required String action,
    required String done,
    required Future<void> Function(String reason) send,
    bool needed = false,
    bool danger = false,
  }) async {
    final ok = await showSwSheet<bool>(
      context,
      builder: (_) => _ReasonSheet(
        title: title,
        body: body,
        hint: hint,
        action: action,
        needed: needed,
        danger: danger,
        send: send,
      ),
    );
    if (ok == true && mounted) toast(context, done);
  }
}

/// Puts a past order back in the cart.
class ReorderButton extends StatefulWidget {
  const ReorderButton(this.o, {super.key, this.compact = false});
  final Order o;
  final bool compact;

  @override
  State<ReorderButton> createState() => _ReorderButtonState();
}

class _ReorderButtonState extends State<ReorderButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => SwButton(
    'Reorder',
    kind: BtnKind.secondary,
    icon: Icons.replay_rounded,
    compact: widget.compact,
    loading: _busy,
    onPressed: () async {
      setState(() => _busy = true);
      await reorderFlow(context, widget.o);
      if (mounted) setState(() => _busy = false);
    },
  );
}

/// Says what will happen, takes a reason, and does it.
class _ReasonSheet extends StatefulWidget {
  const _ReasonSheet({
    required this.title,
    required this.body,
    required this.hint,
    required this.action,
    required this.needed,
    required this.danger,
    required this.send,
  });
  final String title;
  final String body;
  final String hint;
  final String action;
  final bool needed;
  final bool danger;
  final Future<void> Function(String reason) send;

  @override
  State<_ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<_ReasonSheet> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _text.text.trim();
    if (widget.needed && reason.isEmpty) {
      setState(() => _error = 'Say what happened first');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.send(reason);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apiErrorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: T.heading),
        const SizedBox(height: 4),
        Text(widget.body, style: T.small),
        const SizedBox(height: 16),
        SwField(
          controller: _text,
          hint: widget.hint,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: T.small.tint(Sw.danger)),
        ],
        const SizedBox(height: 16),
        SwButton(
          widget.action,
          kind: widget.danger ? BtnKind.danger : BtnKind.primary,
          loading: _busy,
          onPressed: _send,
        ),
        const SizedBox(height: 8),
        SwButton(
          widget.danger ? 'Keep my order' : 'Not now',
          kind: BtnKind.quiet,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

/// Pays for the order, or says how paying went and what is coming back.
class PaymentCard extends StatefulWidget {
  const PaymentCard(this.o, this.payment, {super.key});
  final Order o;
  final Payment payment;

  @override
  State<PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends State<PaymentCard> {
  late final TextEditingController _phone;
  late Network _network;
  bool _busy = false;
  String? _error;

  /// Moves the time left on.
  Timer? _clock;

  bool get _open =>
      widget.payment.status == 'pending' &&
      widget.o.status == OrderStatus.awaitingPayment;

  @override
  void initState() {
    super.initState();
    final own = context.act.phone;
    final last = widget.payment.last;
    // A last try from another number is never swapped for the account's own.
    final other = last != null && !own.replaceAll(' ', '').endsWith(last.last4);
    _phone = TextEditingController(text: other ? '' : own);
    _network = last?.network ?? Network.ofPhone(own);
    _tick();
  }

  @override
  void didUpdateWidget(PaymentCard old) {
    super.didUpdateWidget(old);
    _tick();
  }

  void _tick() {
    if (!_open) {
      _clock?.cancel();
      _clock = null;
    } else {
      _clock ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final phone = _phone.text.trim();
    if (phone.isEmpty) {
      setState(() => _error = 'Enter the number to pay from');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await context.act.payOrder(widget.o, _network, phone);
    } catch (e) {
      error = apiErrorText(e);
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    final last = p.last;
    return SwCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_open) ..._toPay(p, last) else ..._after(p, last),
          for (final r in p.refunds) ...[
            const Hairline(vertical: 12),
            Text('Refund of ${mk(r.amount)}', style: T.label.fig),
            const SizedBox(height: 2),
            Text(
              r.sent
                  ? 'Sent to the number you paid with'
                  : 'On its way to the number you paid with',
              style: T.meta,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _toPay(Payment p, Charge? last) {
    final left = p.expiresAt.difference(DateTime.now()).inSeconds;
    final inTime = left > 0;
    final waiting = last?.status == 'processing';
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              waiting ? 'Check your phone' : 'Pay ${mk(p.amount)}',
              style: T.heading.fig,
            ),
          ),
          if (inTime)
            Text(
              '${left ~/ 60}:${two(left % 60)}',
              semanticsLabel: '${left ~/ 60 + 1} minutes left to pay',
              style: T.heading.fig,
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        waiting
            ? 'Enter your PIN in the ${last!.network.label} message on the number ending ${last.last4}. This page changes by itself when it’s paid.'
            : inTime
            ? 'The restaurant gets your order once it’s paid.'
            : 'The time to pay has run out. We’re closing this order.',
        style: T.small,
      ),
      if (p.canPay && inTime) ...[
        if (last?.status == 'failed') ...[
          const SizedBox(height: 8),
          Text(
            'The payment from the number ending ${last!.last4} didn’t go through. You can try again.',
            style: T.small.tint(Sw.danger),
          ),
        ],
        const SizedBox(height: 12),
        SwField(
          controller: _phone,
          hint: 'Number to pay from',
          icon: Icons.phone_iphone_rounded,
          keyboardType: TextInputType.phone,
          inputFormatters: [LengthLimitingTextInputFormatter(32)],
          onChanged: (v) => setState(() => _network = Network.ofPhone(v)),
        ),
        const SizedBox(height: 4),
        for (final n in Network.values)
          OptionRow(
            title: n.label,
            selected: n == _network,
            onTap: () => setState(() => _network = n),
          ),
        if (_error != null) ...[
          Text(_error!, style: T.small.tint(Sw.danger)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
        SwButton('Pay now', loading: _busy, onPressed: _pay),
      ],
    ];
  }

  List<Widget> _after(Payment p, Charge? last) => [
    Text(switch (p.status) {
      'paid' => 'Paid ${mk(p.amount)}',
      'verifying' => 'We’re checking your payment',
      _ => 'Not paid',
    }, style: T.heading.fig),
    const SizedBox(height: 4),
    Text(switch (p.status) {
      'paid' =>
        last == null
            ? 'With mobile money'
            : 'With ${last.network.label}, number ending ${last.last4}',
      'verifying' =>
        'Your mobile money network hasn’t confirmed it yet. Don’t pay again: the order goes on by itself, or your money comes back.',
      _ when const {'to_be_refunded', 'under_review'}.contains(last?.status) =>
        'Money arrived for this order after it closed. It goes back to you.',
      _ => 'This order was closed before it was paid.',
    }, style: T.small),
  ];
}

/// The order's state on an orange card: what is happening, since when, and a
/// bar of how far along it is.
class _StatusCard extends StatelessWidget {
  const _StatusCard(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final live = o.active;
    final ink = live ? Sw.onAccent : Sw.text;
    final since = o.detail?.timeOf(o.status);
    final sub = o.scheduledFor != null && live
        ? 'For ${timeLabel(o.scheduledFor!)}'
        : since == null
        ? 'Ordered ${o.when}'
        : live
        ? 'Since ${timeLabel(since)}'
        : capital(timeLabel(since));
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
          Text(o.headline, style: T.heading.tint(ink)),
          const SizedBox(height: 3),
          Text(sub, style: T.small.fig.tint(ink.withValues(alpha: 0.72))),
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

/// The steps to the food, with when each happened.
class _Timeline extends StatelessWidget {
  const _Timeline(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) {
    final steps = o.steps;
    final at = steps.indexOf(o.status);
    return Column(
      children: [
        for (final (i, s) in steps.indexed)
          _step(s, i, at, last: i == steps.length - 1),
      ],
    );
  }

  Widget _step(OrderStatus st, int i, int now, {required bool last}) {
    final current = i == now && o.active;
    final bad = st.failed;
    final done = i < now || (i == now && !o.active);
    final nextDone = i < now;
    final at = i <= now ? o.detail?.timeOf(st) : null;
    final label = i < now && st == OrderStatus.awaitingPayment
        ? 'Placed'
        : i < now && st == OrderStatus.pending
        ? 'Sent to the restaurant'
        : o.stepLabel(st);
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
                    label,
                    style: current
                        ? T.heading
                        : T.label.regular.tint(done ? Sw.text : Sw.text3),
                  ),
                  if (at != null) ...[
                    const SizedBox(height: 1),
                    Text(capital(timeLabel(at)), style: T.meta.fig),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
