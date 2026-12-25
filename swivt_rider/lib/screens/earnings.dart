import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'shell.dart';

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key, this.standalone = false});

  /// Pushed on its own (with a back button) rather than shown as a tab.
  final bool standalone;

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  int? _day;

  Future<void> _move(BuildContext context, {required bool deposit}) async {
    final s = context.act;
    final res = await showSwSheet<(int, Payout)>(
      context,
      builder: (_) => _MoneySheet(
        deposit: deposit,
        max: deposit ? s.cashInHand : s.balance,
        initialVia: s.payoutTo,
        validate: (a) => deposit
            ? (a > s.cashInHand ? 'You hold ${mk(s.cashInHand)} in cash' : null)
            : a < Rules.minCashOut
            ? 'The smallest cash out is ${mk(Rules.minCashOut)}'
            : a > s.balance
            ? 'You have ${mk(s.balance)} to cash out'
            : null,
      ),
    );
    if (res == null || !context.mounted) return;
    final (amount, via) = res;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Processing(
        deposit: deposit,
        amount: amount,
        via: via,
        phone: s.phone,
      ),
    );
    if (ok != true || !context.mounted) {
      if (context.mounted) toast(context, 'Cancelled. No money moved');
      return;
    }
    final err = deposit ? s.depositCash(amount, via) : s.cashOut(amount, via);
    toast(
      context,
      err ??
          (deposit
              ? '${mk(amount)} deposited. You hold ${mk(s.cashInHand)} in cash'
              : '${mk(amount)} sent to ${via.label}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final week = s.week;
    final maxDay = week.fold(1, (a, d) => d.$2 > a ? d.$2 : a);
    final sel = _day ?? week.length - 1;

    final children = <Widget>[
      if (widget.standalone) const SizedBox(height: 16),
      Text('This week', style: T.meta),
      Text(mk(s.earnedThisWeek), style: T.display.copyWith(fontSize: 40).fig),
      const SizedBox(height: 20),
      // The week is the moment here: one bar per day, the chosen day lit.
      SizedBox(
        height: 160,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, (day, amount)) in week.indexed)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _day = i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedContainer(
                        duration: Sw.slow,
                        curve: Sw.ease,
                        height: 4 + 120 * amount / maxDay,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: i == sel ? Sw.accent : Sw.surface3,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        weekday(day).substring(0, 2),
                        style: T.meta.tint(i == sel ? Sw.text : Sw.text3),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '${dayLabel(week[sel].$1)}: ${mk(week[sel].$2)} from ${s.jobsOn(week[sel].$1).length} deliveries',
        style: T.small.fig,
      ),
      const SizedBox(height: 28),
      SwCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Balance', style: T.meta),
            const SizedBox(height: 4),
            Text(mk(s.balance), style: T.title.fig),
            const SizedBox(height: 4),
            Text('Ready to cash out to mobile money', style: T.meta),
            const SizedBox(height: 16),
            SwButton(
              'Cash out',
              compact: true,
              onPressed: s.balance < Rules.minCashOut
                  ? null
                  : () => _move(context, deposit: false),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SwCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Cash in hand', style: T.meta),
                const Spacer(),
                Text('Limit ${mk(Rules.cashLimit)}', style: T.meta.fig),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              mk(s.cashInHand),
              style: T.title.fig.tint(s.overCashLimit ? Sw.star : Sw.text),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (s.cashInHand / Rules.cashLimit).clamp(0, 1),
                minHeight: 6,
                color: s.overCashLimit ? Sw.star : Sw.text2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.overCashLimit
                  ? 'Over the limit: no cash orders until you deposit'
                  : 'Cash you collected from customers. It belongs to DumaBuy until you deposit it',
              style: T.meta,
            ),
            const SizedBox(height: 16),
            SwButton(
              'Deposit cash',
              kind: BtnKind.secondary,
              compact: true,
              onPressed: s.cashInHand == 0
                  ? null
                  : () => _move(context, deposit: true),
            ),
          ],
        ),
      ),
      const SizedBox(height: 28),
      Text('ACTIVITY', style: T.caps),
      const SizedBox(height: 4),
      for (final t in s.ledger.take(12))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title, style: T.label.regular),
                    const SizedBox(height: 2),
                    Text('${t.detail} · ${dayLabel(t.at)}', style: T.meta),
                  ],
                ),
              ),
              Text(
                t.kind == TxKind.deposit
                    ? mk(t.amount)
                    : '${t.amount > 0 ? '+' : '-'}${mk(t.amount.abs())}',
                style: T.small.fig.tint(
                  t.kind == TxKind.deposit
                      ? Sw.text2
                      : t.amount > 0
                      ? Sw.success
                      : Sw.text2,
                ),
              ),
            ],
          ),
        ),
    ];

    if (!widget.standalone) {
      return FrostPage(
        bottom: shellBottomInset(context),
        header: Center(
          child: Text(
            'Earnings',
            style: T.heading.copyWith(letterSpacing: -0.35),
          ),
        ),
        children: children,
      );
    }
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(Sw.pad, 0, Sw.pad, 32),
      children: children,
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const TopBar('Earnings'),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _MoneySheet extends StatefulWidget {
  const _MoneySheet({
    required this.deposit,
    required this.max,
    required this.initialVia,
    required this.validate,
  });
  final bool deposit;
  final int max;
  final Payout initialVia;
  final String? Function(int) validate;

  @override
  State<_MoneySheet> createState() => _MoneySheetState();
}

class _MoneySheetState extends State<_MoneySheet> {
  late final _ctrl = TextEditingController(text: '${widget.max}');
  late Payout _via = widget.initialVia;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int? get _v => int.tryParse(_ctrl.text);

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final err = v == null ? null : widget.validate(v);
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        Sw.pad,
        20,
        Sw.pad,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        Text(widget.deposit ? 'Deposit cash' : 'Cash out', style: T.heading),
        const SizedBox(height: 4),
        Text(
          widget.deposit
              ? 'Send the cash you collected to DumaBuy from your mobile money'
              : 'Arrives in a few minutes',
          style: T.meta,
        ),
        const SizedBox(height: 16),
        SwField(
          controller: _ctrl,
          prefix: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            child: Text('MK', style: T.label.regular.tint(Sw.text3)),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(7),
          ],
          errorText: err,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: SwChip(
            'All of it · ${mk(widget.max)}',
            onTap: () => setState(() => _ctrl.text = '${widget.max}'),
          ),
        ),
        const SizedBox(height: 16),
        Text(widget.deposit ? 'From' : 'To', style: T.label),
        for (final p in Payout.values)
          OptionRow(
            leading: Icons.phone_android_rounded,
            title: p.label,
            selected: _via == p,
            onTap: () => setState(() => _via = p),
          ),
        const SizedBox(height: 16),
        SwButton(
          v == null || v == 0
              ? 'Enter an amount'
              : '${widget.deposit ? 'Deposit' : 'Cash out'} ${mk(v)}',
          onPressed: v == null || v == 0 || err != null
              ? null
              : () => Navigator.pop(context, (v, _via)),
        ),
      ],
    );
  }
}

/// Mobile-money round trip. Approves itself after a few seconds in this build.
class _Processing extends StatefulWidget {
  const _Processing({
    required this.deposit,
    required this.amount,
    required this.via,
    required this.phone,
  });
  final bool deposit;
  final int amount;
  final Payout via;
  final String phone;

  @override
  State<_Processing> createState() => _ProcessingState();
}

class _ProcessingState extends State<_Processing> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(Duration(seconds: widget.deposit ? 4 : 2), () {
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.phone_android_rounded, size: 32, color: Sw.text2),
          const SizedBox(height: 16),
          Text(
            widget.deposit ? 'Approve on your phone' : 'Sending your money',
            style: T.heading,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            widget.deposit
                ? 'We sent a payment request for ${mk(widget.amount)} to ${widget.phone} through ${widget.via.label}. Enter your PIN to approve it.'
                : '${mk(widget.amount)} to ${widget.phone} on ${widget.via.label}',
            style: T.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const LinearProgressIndicator(minHeight: 4),
          const SizedBox(height: 16),
          SwButton(
            'Cancel',
            kind: BtnKind.secondary,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}
