import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/orders.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/repeat.dart';
import '../widgets/ui.dart';
import 'order_screen.dart';

/// Opens an unpaid order with paying in front, so leaving that, paid or not,
/// ends on the order.
void goPay(NavigatorState nav, String reference) {
  nav.push(
    MaterialPageRoute<void>(builder: (_) => OrderScreen(reference: reference)),
  );
  nav.push(
    MaterialPageRoute<void>(
      builder: (_) => PaymentScreen(reference: reference),
    ),
  );
}

/// Pays for an order with mobile money: asks for the number, says how to
/// approve it on the phone, and closes by itself once it is paid. The order's
/// own page is always under it.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.reference});
  final String reference;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _phone = TextEditingController();
  Network? _network;
  bool _busy = false;

  /// Whether the order is being put back in the cart.
  bool _changing = false;
  String? _error;

  /// Why the order couldn't be read.
  Object? _unread;

  /// Moves the time left on.
  Timer? _clock;

  /// Shows that it is paid for a moment before leaving.
  Timer? _leaving;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final o = context.store.orderBy(widget.reference);
    final p = o?.detail?.payment;
    if (o == null || p == null) return;
    if (_network == null) _fill(p.last);
    if (_open(o, p)) {
      _clock ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _clock?.cancel();
      _clock = null;
    }
    if (p.status == 'paid') {
      _leaving ??= Timer(const Duration(milliseconds: 2500), _leave);
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _leaving?.cancel();
    _phone.dispose();
    super.dispose();
  }

  bool _open(Order o, Payment p) =>
      p.status == 'pending' && o.status == OrderStatus.awaitingPayment;

  void _fill(Charge? last) {
    final own = context.act.phone;
    // A last try from another number is never swapped for the account's own.
    final other = last != null && !own.replaceAll(' ', '').endsWith(last.last4);
    _phone.text = other ? '' : own;
    _network = last?.network ?? Network.ofPhone(own);
  }

  void _leave() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pop(context);
    }
  }

  /// Leaving before it is paid: the cart is empty by now, so say where the
  /// order is, and offer it back.
  Future<void> _onBack(Order o) async {
    if (_changing) return;
    final change = await askUnpaid(context, o, other: 'Pay later');
    if (change == null || !mounted) return;
    if (!change) return _leave();
    setState(() => _changing = true);
    await changeOrderFlow(context, o);
    if (mounted) setState(() => _changing = false);
  }

  Future<void> _read() async {
    try {
      await context.act.readOrder(widget.reference);
      if (mounted && _unread != null) setState(() => _unread = null);
    } catch (e) {
      if (mounted) setState(() => _unread = e);
    }
  }

  Future<void> _pay(Order o) async {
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
      await context.act.payOrder(o, _network!, phone);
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
    final o = context.store.orderBy(widget.reference);
    final p = o?.detail?.payment;
    if (o == null || p == null) {
      return OrderUnread(
        title: 'Payment',
        subtitle: o?.restaurant,
        error: _unread,
        retry: () {
          setState(() => _unread = null);
          _read();
        },
      );
    }
    final open = _open(o, p);
    final left = p.expiresAt.difference(DateTime.now()).inSeconds;
    final (String view, List<Widget> content) = switch (p.status) {
      _ when _changing => (
        'changing',
        [
          ..._heading(
            'Changing your order',
            'Your dishes are going back in your cart.',
          ),
          const _Notice(text: 'One moment'),
        ],
      ),
      'paid' => ('paid', _paid(o, p)),
      'verifying' => (
        'verifying',
        _message(
          Icons.hourglass_top_rounded,
          'We’re checking your payment',
          'Your mobile money network hasn’t confirmed it yet. Don’t pay again: the order goes on by itself, or your money comes back.',
        ),
      ),
      _ when open && p.last?.status == 'processing' => (
        'waiting',
        _waiting(p, p.last!, left),
      ),
      // The API decides this, since the phone's clock may be wrong.
      _ when open && p.canPay => ('form', _form(o, p, left)),
      _ when open => (
        'late',
        _message(
          Icons.timer_off_outlined,
          'The time to pay has run out',
          'We’re closing this order.',
        ),
      ),
      _ => (
        'closed',
        _message(
          Icons.block_rounded,
          'This order is closed',
          p.comesBack
              ? 'Money arrived for it after it closed. It goes back to you.'
              : 'It was closed before it was paid.',
        ),
      ),
    };
    return PopScope(
      canPop: !_changing && !(open && (p.canPay || left > 0)),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack(o);
      },
      child: Scaffold(
        body: Repeat(
          every: o.status == OrderStatus.awaitingPayment
              ? const Duration(seconds: 4)
              : null,
          read: _read,
          child: BarPage(
            bar: TopBar('Payment', subtitle: '${o.restaurant}, ${o.code}'),
            builder: (_, top) => ListView(
              padding: EdgeInsets.fromLTRB(
                Sw.pad,
                top + 16,
                Sw.pad,
                MediaQuery.paddingOf(context).bottom + 32,
              ),
              children: [
                if (_unread != null && open) ...[
                  Text(
                    'Not up to date. ${apiErrorText(_unread!)}',
                    style: T.small.tint(Sw.danger),
                  ),
                  const SizedBox(height: 16),
                ],
                FadeRise(
                  key: ValueKey(view),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: content,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _heading(String title, String body) => [
    Text('MOBILE MONEY', style: T.caps),
    const SizedBox(height: 10),
    Semantics(liveRegion: true, child: Text(title, style: T.display.fig)),
    const SizedBox(height: 8),
    Text(body, style: T.body),
    const SizedBox(height: 24),
  ];

  List<Widget> _form(Order o, Payment p, int left) => [
    ..._heading(
      'Pay ${mk(p.amount)}',
      '${o.restaurant} gets your order once it’s paid.',
    ),
    if (p.last?.status == 'failed') ...[
      _Notice(
        icon: Icons.error_outline_rounded,
        color: Sw.danger,
        text:
            'The payment from the number ending ${p.last!.last4} didn’t go through. You can try again.',
      ),
      const SizedBox(height: 16),
    ],
    SwSegment(
      options: [for (final n in Network.values) n.label],
      index: _network!.index,
      onChanged: (i) => setState(() => _network = Network.values[i]),
    ),
    const SizedBox(height: 12),
    SwField(
      controller: _phone,
      hint: 'Number to pay from',
      icon: Icons.phone_iphone_rounded,
      keyboardType: TextInputType.phone,
      inputFormatters: [LengthLimitingTextInputFormatter(32)],
      onChanged: (v) => setState(() => _network = Network.ofPhone(v)),
    ),
    if (_error != null) ...[
      const SizedBox(height: 12),
      Text(_error!, style: T.small.tint(Sw.danger)),
    ],
    const SizedBox(height: 16),
    SwButton('Pay now', loading: _busy, onPressed: () => _pay(o)),
    if (left > 0) ...[
      const SizedBox(height: 16),
      _Notice(
        icon: Icons.schedule_rounded,
        text: 'Time left to pay',
        left: left,
      ),
    ],
  ];

  List<Widget> _waiting(Payment p, Charge c, int left) => [
    ..._heading(
      'Check your phone',
      'We sent a payment request to the number ending ${c.last4}.',
    ),
    SwCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          _Fact('Amount', mk(p.amount)),
          const Hairline(),
          _Fact('Network', c.network.label),
          const Hairline(),
          _Fact('Number', 'Ending ${c.last4}'),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _Notice(text: 'Waiting for your payment', left: left > 0 ? left : null),
    const SizedBox(height: 24),
    for (final (i, step) in [
      'Open the ${c.network.label} message on that phone.',
      'Check the amount and enter your PIN.',
      'Come back here. This page changes by itself when it’s paid.',
    ].indexed)
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Sw.surface2,
                shape: BoxShape.circle,
                border: Border.all(color: Sw.line),
              ),
              child: Text(
                '${i + 1}',
                textScaler: TextScaler.noScaling,
                style: T.meta.fig.tint(Sw.text2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(step, style: T.body)),
          ],
        ),
      ),
  ];

  List<Widget> _paid(Order o, Payment p) {
    // Keeps the amount on one line.
    final amount = mk(p.amount).replaceAll(' ', '\u00a0');
    return _message(
      Icons.check_rounded,
      'Payment received',
      o.scheduledFor == null
          ? '${o.restaurant} has your order. You paid $amount.'
          : '${o.restaurant} has your order for ${timeLabel(o.scheduledFor!)}. You paid $amount.',
      color: Sw.success,
    );
  }

  List<Widget> _message(
    IconData icon,
    String title,
    String body, {
    Color? color,
  }) => [
    const SizedBox(height: 72),
    Center(
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.14) ?? Sw.surface2,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 36, color: color ?? Sw.text2),
      ),
    ),
    const SizedBox(height: 20),
    SizedBox(
      width: double.infinity,
      child: Semantics(
        liveRegion: true,
        child: Text(title, textAlign: TextAlign.center, style: T.title),
      ),
    ),
    const SizedBox(height: 8),
    SizedBox(
      width: double.infinity,
      child: Text(body, textAlign: TextAlign.center, style: T.body.fig),
    ),
    const SizedBox(height: 28),
    SwButton('See your order', kind: BtnKind.secondary, onPressed: _leave),
  ];
}

/// A detail of the payment, its name over it.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: T.meta),
        const SizedBox(height: 2),
        Text(value, style: T.label.fig),
      ],
    ),
  );
}

/// One line on how paying is going, with the seconds [left] when they count.
/// Without an [icon] it spins.
class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.icon, this.color, this.left});
  final String text;
  final IconData? icon;
  final Color? color;
  final int? left;

  @override
  Widget build(BuildContext context) {
    final color = this.color, left = this.left;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.08) ?? Sw.surface1,
        borderRadius: BorderRadius.circular(Sw.rControl),
        border: Border.all(color: color?.withValues(alpha: 0.3) ?? Sw.line),
      ),
      child: Row(
        children: [
          icon == null
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Sw.text3,
                  ),
                )
              : Icon(icon, size: 18, color: color ?? Sw.text2),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: T.small.tint(Sw.text))),
          if (left != null) ...[
            const SizedBox(width: 12),
            Text(
              '${two(left ~/ 60)}:${two(left % 60)}',
              semanticsLabel: '${left ~/ 60 + 1} minutes left to pay',
              style: T.label.fig,
            ),
          ],
        ],
      ),
    );
  }
}
