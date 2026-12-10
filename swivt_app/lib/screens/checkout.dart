import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/slide_confirm.dart';
import '../widgets/ui.dart';
import 'addresses.dart';
import 'entry.dart';
import 'order_screen.dart';
import 'payments.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Fulfilment _mode = Fulfilment.delivery;
  DateTime? _slot;
  String _repeat = 'Once';
  late PayMethod _pay;

  /// The mobile money number the request goes to, when paying that way.
  String? _payNumber;
  bool _useWallet = false;
  bool _placing = false;
  final _riderNote = TextEditingController();

  @override
  void initState() {
    super.initState();
    final s = context.act;
    _riderNote.text = s.address?.note ?? '';
    final p = s.preferredPay;
    _pay = p?.method ?? PayMethod.cash;
    _payNumber = p?.method.mobileMoney == true ? p!.number : null;
  }

  void _usePay(PayMethod method, [String? number]) => setState(() {
    _pay = method;
    _payNumber = method.mobileMoney ? number : null;
  });

  @override
  void dispose() {
    _riderNote.dispose();
    super.dispose();
  }

  Future<void> _pickSlot(Restaurant r) async {
    final res = await showScheduleSheet(context, r, _slot, _repeat);
    if (res != null) {
      setState(() {
        _slot = res.$1;
        _repeat = res.$2;
      });
    }
  }

  Future<void> _pickPay() async {
    final s = context.act;
    // Pops a saved method, a bare wallet/cash method, or 'add' for a new number.
    final v = await showSwSheet<Object>(
      context,
      builder: (c) {
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
          children: [
            Text('Pay with', style: T.heading),
            const SizedBox(height: 8),
            for (final p in s.payMethods)
              OptionRow(
                leading: p.method.icon,
                title: p.title,
                subtitle: p.method.mobileMoney
                    ? 'Approve with your PIN on ${p.number}'
                    : '${p.detail} · Expires 08/28',
                selected:
                    p.method == _pay &&
                    (!p.method.mobileMoney || p.number == _payNumber),
                onTap: () => Navigator.pop(c, p),
              ),
            OptionRow(
              leading: PayMethod.wallet.icon,
              title: PayMethod.wallet.label,
              subtitle: 'Balance ${mk(s.wallet)}',
              selected: _pay == PayMethod.wallet,
              onTap: () => Navigator.pop(c, PayMethod.wallet),
            ),
            OptionRow(
              leading: PayMethod.cash.icon,
              title: _mode == Fulfilment.pickup
                  ? 'Cash at the counter'
                  : PayMethod.cash.label,
              subtitle: _mode == Fulfilment.delivery
                  ? 'Pay the rider when your food arrives'
                  : 'Pay when you collect',
              selected: _pay == PayMethod.cash,
              onTap: () => Navigator.pop(c, PayMethod.cash),
            ),
            const SizedBox(height: 12),
            SwButton(
              'Add mobile money',
              kind: BtnKind.secondary,
              icon: Icons.add_rounded,
              onPressed: () => Navigator.pop(c, 'add'),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    switch (v) {
      case SavedPay p:
        _usePay(p.method, p.number);
      case PayMethod m:
        _usePay(m);
      case 'add':
        final p = await showMobileMoneySheet(context);
        if (p != null && mounted) _usePay(p.method, p.number);
    }
  }

  Future<void> _place() async {
    final s = context.act;
    final r = s.cartRestaurant!;
    if (!r.open && _slot == null) {
      toast(context, '${r.name} is closed now. Pick a time after ${r.opens}');
      _pickSlot(r);
      return;
    }
    if (_mode == Fulfilment.delivery && s.address == null) {
      toast(context, 'Add a delivery address first');
      return;
    }
    final total = s.total(_mode);
    final walletPart = _pay == PayMethod.wallet
        ? total
        : (_useWallet ? min(s.wallet, total) : 0);
    if (_pay == PayMethod.wallet && s.wallet < total) {
      toast(
        context,
        'Your wallet has ${mk(s.wallet)}. Top up or pay another way',
      );
      return;
    }
    final due = total - walletPart;

    setState(() => _placing = true);
    if (due > 0 && _pay.mobileMoney) {
      final ok = await showMobileMoneyDialog(
        context,
        _pay,
        due,
        _payNumber ?? s.phone,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _placing = false);
        toast(context, 'Payment cancelled. Nothing was charged');
        return;
      }
    } else if (due > 0 && _pay == PayMethod.card) {
      await showProcessingDialog(context, 'Charging your card');
    } else {
      await Future.delayed(const Duration(milliseconds: 700));
    }
    if (!mounted) return;

    final res = s.placeOrder(
      mode: _mode,
      pay: _pay,
      scheduledFor: _slot,
      repeat: _repeat,
      useWallet: _useWallet,
      riderNote: _riderNote.text.trim(),
    );
    if (res.error != null) {
      setState(() => _placing = false);
      toast(context, res.error!);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => OrderPlacedScreen(orderId: res.order!.id),
      ),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final r = s.cartRestaurant;
    if (r == null) return const Scaffold();

    final a = s.address;
    final total = s.total(_mode);
    final walletPart = _pay == PayMethod.wallet
        ? total
        : (_useWallet ? min(s.wallet, total) : 0);
    final due = total - walletPart;
    final d = s.discount(_mode);

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar('Checkout', subtitle: r.name),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!s.signedIn) ...[
                              const SizedBox(height: 8),
                              SwCard(
                                color: Sw.surface2,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Sign in to place your order. Your cart stays as it is.',
                                        style: T.small.tint(Sw.text),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    SwButton(
                                      'Sign in',
                                      compact: true,
                                      expand: false,
                                      onPressed: () async {
                                        final ok = await go<bool>(
                                          context,
                                          const LoginScreen(returnResult: true),
                                        );
                                        if (ok == true && context.mounted) {
                                          toast(context, 'Signed in');
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            SwSegment(
                              options: const ['Delivery', 'Pickup'],
                              index: _mode.index,
                              onChanged: (i) => setState(() {
                                _mode = Fulfilment.values[i];
                              }),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              _mode == Fulfilment.delivery
                                  ? 'Deliver to'
                                  : 'Pick up from',
                              style: T.heading,
                            ),
                            const SizedBox(height: 10),
                            if (_mode == Fulfilment.delivery) ...[
                              SwCard(
                                onTap: () => showAddressPicker(context),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 20,
                                      color: Sw.text2,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: a == null
                                          ? Text(
                                              'Add a delivery address',
                                              style: T.label.regular,
                                            )
                                          : Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(a.label, style: T.label),
                                                const SizedBox(height: 2),
                                                Text(a.full, style: T.meta),
                                              ],
                                            ),
                                    ),
                                    Text('Change', style: T.small),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              SwField(
                                controller: _riderNote,
                                hint:
                                    'Note for the rider, like the gate colour',
                                icon: Icons.notes_rounded,
                              ),
                            ] else
                              SwCard(
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.storefront_outlined,
                                      size: 20,
                                      color: Sw.text2,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(r.name, style: T.label),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${r.address} · ${r.distanceKm} km away',
                                            style: T.meta.fig,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 24),
                            Text('When', style: T.heading),
                            const SizedBox(height: 4),
                            OptionRow(
                              title: 'As soon as possible',
                              subtitle: r.open
                                  ? r.eta
                                  : 'Closed until ${r.opens}',
                              enabled: r.open,
                              selected: _slot == null && r.open,
                              onTap: () => setState(() {
                                _slot = null;
                                _repeat = 'Once';
                              }),
                            ),
                            OptionRow(
                              title: _slot == null
                                  ? 'Schedule for later'
                                  : '${dayLabel(_slot!)}, ${clock(_slot!)}',
                              subtitle: _slot == null
                                  ? 'Pick a time, and repeat it if you like'
                                  : 'Repeats: $_repeat',
                              selected: _slot != null,
                              onTap: () => _pickSlot(r),
                            ),
                            const SizedBox(height: 16),
                            Text('Payment', style: T.heading),
                            const SizedBox(height: 10),
                            SwCard(
                              onTap: _pickPay,
                              child: Row(
                                children: [
                                  Icon(_pay.icon, size: 20, color: Sw.text2),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _pay == PayMethod.cash &&
                                                  _mode == Fulfilment.pickup
                                              ? 'Cash at the counter'
                                              : _pay.label,
                                          style: T.label,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(switch (_pay) {
                                          PayMethod.airtel ||
                                          PayMethod.mpamba =>
                                            'We\'ll send a request to ${_payNumber ?? s.phone}',
                                          PayMethod.card => 'Expires 08/28',
                                          PayMethod.wallet =>
                                            'Balance ${mk(s.wallet)}',
                                          PayMethod.cash =>
                                            'Have ${mk(due)} ready',
                                        }, style: T.meta.fig),
                                      ],
                                    ),
                                  ),
                                  Text('Change', style: T.small),
                                ],
                              ),
                            ),
                            if (_pay != PayMethod.wallet && s.wallet > 0) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Use wallet balance first',
                                          style: T.label.regular,
                                        ),
                                        Text(
                                          '${mk(s.wallet)} available',
                                          style: T.meta.fig,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: _useWallet,
                                    onChanged: (v) =>
                                        setState(() => _useWallet = v),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 24),
                            Text('Summary', style: T.heading),
                            const SizedBox(height: 8),
                            for (final l in s.cart)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '${l.qty}×',
                                        style: T.small.fig,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        l.item.name,
                                        style: T.small.tint(Sw.text),
                                      ),
                                    ),
                                    Text(mk(l.total), style: T.small.fig),
                                  ],
                                ),
                              ),
                            const Hairline(vertical: 8),
                            InfoRow('Subtotal', mk(s.subtotal)),
                            if (_mode == Fulfilment.delivery)
                              InfoRow(
                                'Delivery fee',
                                s.deliveryFee(_mode) == 0
                                    ? 'Free'
                                    : mk(s.deliveryFee(_mode)),
                              ),
                            InfoRow('Service fee', mk(s.fee(_mode))),
                            if (d > 0)
                              InfoRow(
                                'Promo ${s.coupon!.code}',
                                '-${mk(d)}',
                                valueColor: Sw.success,
                              ),
                            const Hairline(vertical: 6),
                            InfoRow('Total', mk(total), strong: true),
                            // How the total is paid: never shown as a minus,
                            // which read like a negative balance.
                            if (walletPart > 0) ...[
                              InfoRow('Paid from your wallet', mk(walletPart)),
                              if (due > 0)
                                InfoRow(
                                  _pay == PayMethod.cash
                                      ? 'Rest in cash'
                                      : 'Rest with ${_pay.label}',
                                  mk(due),
                                )
                              else
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Your wallet covers it all. ${mk(s.wallet - walletPart)} stays in your wallet',
                                    style: T.meta.tint(Sw.success),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              'You can cancel for free until ${r.name} accepts the order',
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
            child: SlideToConfirm(
              label: due == 0 && walletPart > 0
                  ? 'Slide to order · from wallet'
                  : 'Slide to order · ${mk(due)}',
              loading: _placing,
              onConfirmed: s.signedIn ? _place : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── Schedule

Future<(DateTime, String)?> showScheduleSheet(
  BuildContext context,
  Restaurant r,
  DateTime? current,
  String repeat,
) {
  return showSwSheet<(DateTime, String)>(
    context,
    builder: (_) => _ScheduleSheet(r, current, repeat),
  );
}

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet(this.r, this.current, this.repeat);
  final Restaurant r;
  final DateTime? current;
  final String repeat;
  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  int _day = 0;
  late DateTime? _slot = widget.current;
  late String _repeat = widget.repeat;

  (int, int) _hm(String s) =>
      (int.parse(s.split(':')[0]), int.parse(s.split(':')[1]));

  List<DateTime> _slots(int day) {
    final now = DateTime.now();
    final base = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(days: day));
    final (oh, om) = _hm(widget.r.opens);
    final (ch, cm) = _hm(widget.r.closes);
    var t = base.add(Duration(hours: oh, minutes: om + 30));
    final end = base.add(Duration(hours: ch, minutes: cm));
    final earliest = now.add(const Duration(minutes: 60));
    final out = <DateTime>[];
    while (!t.isAfter(end)) {
      if (t.isAfter(earliest)) out.add(t);
      t = t.add(const Duration(minutes: 30));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final slots = _slots(_day);
    final days = List.generate(3, (i) => DateTime.now().add(Duration(days: i)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Schedule your order', style: T.heading),
          const SizedBox(height: 4),
          Text(
            '${widget.r.name} is open ${widget.r.opens}–${widget.r.closes}',
            style: T.meta.fig,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < days.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                SwChip(
                  i == 0
                      ? 'Today'
                      : i == 1
                      ? 'Tomorrow'
                      : '${weekday(days[i])} ${dayMonth(days[i])}',
                  selected: i == _day,
                  onTap: () => setState(() => _day = i),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (slots.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('No times left today. Try tomorrow.', style: T.small),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in slots)
                      SwChip(
                        clock(t),
                        selected: _slot == t,
                        onTap: () => setState(() => _slot = t),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text('Repeat', style: T.label),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final r in const ['Once', 'Weekdays', 'Every week'])
                SwChip(
                  r,
                  selected: _repeat == r,
                  onTap: () => setState(() => _repeat = r),
                ),
            ],
          ),
          const SizedBox(height: 20),
          SwButton(
            _slot == null
                ? 'Pick a time'
                : 'Schedule for ${dayLabel(_slot!).toLowerCase()}, ${clock(_slot!)}',
            onPressed: _slot == null
                ? null
                : () => Navigator.pop(context, (_slot!, _repeat)),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── Payment dialogs

/// Mobile money: the customer approves a push request on their phone.
/// Resolves true once "approved", false if they cancel.
Future<bool> showMobileMoneyDialog(
  BuildContext context,
  PayMethod pay,
  int amount,
  String phone,
) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MoMoDialog(pay: pay, amount: amount, phone: phone),
  );
  return r ?? false;
}

class _MoMoDialog extends StatefulWidget {
  const _MoMoDialog({
    required this.pay,
    required this.amount,
    required this.phone,
  });
  final PayMethod pay;
  final int amount;
  final String phone;
  @override
  State<_MoMoDialog> createState() => _MoMoDialogState();
}

class _MoMoDialogState extends State<_MoMoDialog> {
  static const _wait = 5;
  int _s = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _s++);
      if (_s >= _wait) {
        t.cancel();
        Navigator.pop(context, true);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.phone_iphone_rounded, size: 32, color: Sw.text2),
            const SizedBox(height: 16),
            Text('Approve on your phone', style: T.heading),
            const SizedBox(height: 8),
            Text(
              'We sent a payment request for ${mk(widget.amount)} to ${widget.phone} through ${widget.pay.label}. Enter your PIN on your phone to approve it.',
              style: T.body,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: _s / _wait, minHeight: 4),
            ),
            const SizedBox(height: 8),
            Text('Waiting for approval', style: T.meta),
            const SizedBox(height: 20),
            SwButton(
              'Cancel payment',
              kind: BtnKind.secondary,
              compact: true,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showProcessingDialog(BuildContext context, String label) async {
  final nav = Navigator.of(context);
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => Dialog(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 16),
            Text(label, style: T.label.regular),
          ],
        ),
      ),
    ),
  );
  await Future.delayed(const Duration(milliseconds: 1600));
  nav.pop();
}
