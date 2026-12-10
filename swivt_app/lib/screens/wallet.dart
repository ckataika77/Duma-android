import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'checkout.dart';

class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  Future<void> _topUp(BuildContext context) async {
    final s = context.act;
    final res = await showSwSheet<(int, PayMethod)>(
      context,
      builder: (_) => const _TopUpSheet(),
    );
    if (res == null || !context.mounted) return;
    final (amount, via) = res;
    final ok = await showMobileMoneyDialog(context, via, amount, s.phone);
    if (!context.mounted) return;
    if (!ok) {
      toast(context, 'Top up cancelled. Nothing was charged');
      return;
    }
    s.topUp(amount, via);
    toast(context, '${mk(amount)} added to your wallet');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('DumaBuy wallet'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        // The wallet as a card: the one object on this screen.
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Sw.lineStrong),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Sw.surface3, Sw.surface1],
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const SwLogo(height: 18),
                                  const Spacer(),
                                  Text(s.phone, style: T.meta.fig),
                                ],
                              ),
                              const SizedBox(height: 36),
                              Text('Balance', style: T.meta),
                              const SizedBox(height: 4),
                              Text(
                                mk(s.wallet),
                                style: T.display.copyWith(fontSize: 36).fig,
                              ),
                              const SizedBox(height: 16),
                              const RouteMark(progress: 1, width: 40),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SwButton(
                          'Top up',
                          icon: Icons.add_rounded,
                          onPressed: () => _topUp(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Refunds and rewards land here too. You can spend it on any order.',
                          style: T.meta,
                        ),
                        const SizedBox(height: 28),
                        Text('Activity', style: T.heading),
                        const SizedBox(height: 4),
                        for (final t in s.walletTx) _TxRow(t, money: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow(this.t, {required this.money});
  final WalletTx t;
  final bool money;

  @override
  Widget build(BuildContext context) {
    final plus = t.amount > 0;
    final value = money ? mk(t.amount.abs()) : '${t.amount.abs()} pts';
    return Padding(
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
            '${plus ? '+' : '-'}$value',
            style: T.small.fig.tint(plus ? Sw.success : Sw.text2),
          ),
        ],
      ),
    );
  }
}

class _TopUpSheet extends StatefulWidget {
  const _TopUpSheet();
  @override
  State<_TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<_TopUpSheet> {
  int? _amount = 10000;
  PayMethod _via = PayMethod.airtel;
  final _custom = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  int? get _value =>
      _custom.text.isNotEmpty ? int.tryParse(_custom.text) : _amount;
  String? get _error {
    final v = _value;
    if (v == null) return null;
    if (v < 1000) return 'The smallest top up is MK 1,000';
    if (v > 500000) return 'The largest top up is MK 500,000';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
      children: [
        Text('Top up', style: T.heading),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in const [5000, 10000, 20000, 50000])
              SwChip(
                mk(a),
                selected: _custom.text.isEmpty && _amount == a,
                onTap: () => setState(() {
                  _amount = a;
                  _custom.clear();
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SwField(
          controller: _custom,
          hint: 'Another amount',
          prefix: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            child: Text('MK', style: T.label.regular.tint(Sw.text3)),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          errorText: _error,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Text('From', style: T.label),
        for (final p in const [PayMethod.airtel, PayMethod.mpamba])
          OptionRow(
            leading: p.icon,
            title: p.label,
            selected: _via == p,
            onTap: () => setState(() => _via = p),
          ),
        const SizedBox(height: 16),
        SwButton(
          v == null ? 'Choose an amount' : 'Top up ${mk(v)}',
          onPressed: v == null || _error != null
              ? null
              : () => Navigator.pop(context, (v, _via)),
        ),
      ],
    );
  }
}

class LoyaltyScreen extends StatelessWidget {
  const LoyaltyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    const goal = 500;
    final toGo = goal - s.points;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Points'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          '${s.points}',
                          style: T.display.copyWith(fontSize: 48).fig,
                        ),
                        Text('points', style: T.small),
                        const SizedBox(height: 20),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: (s.points / goal).clamp(0, 1),
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          toGo > 0
                              ? '$toGo more points for MK 2,500 wallet credit'
                              : 'You can turn 500 points into MK 2,500',
                          style: T.small.fig,
                        ),
                        const SizedBox(height: 16),
                        SwButton(
                          'Redeem 500 points',
                          onPressed: s.points < goal
                              ? null
                              : () {
                                  final err = context.act.redeemPoints();
                                  toast(
                                    context,
                                    err ?? 'MK 2,500 added to your wallet',
                                  );
                                },
                        ),
                        const SizedBox(height: 28),
                        Text('How you earn', style: T.heading),
                        const SizedBox(height: 8),
                        InfoRow('Every MK 100 on delivered orders', '1 point'),
                        InfoRow('A review with a rating', '20 points'),
                        InfoRow('A friend\'s first order', '200 points'),
                        const SizedBox(height: 28),
                        Text('History', style: T.heading),
                        const SizedBox(height: 4),
                        for (final t in s.pointsTx) _TxRow(t, money: false),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReferScreen extends StatelessWidget {
  const ReferScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Invite friends'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text('You both get MK 2,000', style: T.display),
                        const SizedBox(height: 8),
                        Text(
                          'When a friend signs up with your code and their first order is delivered, you each get MK 2,000 in your wallet.',
                          style: T.body,
                        ),
                        const SizedBox(height: 24),
                        SwCard(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Your code', style: T.meta),
                                    const SizedBox(height: 4),
                                    Text(s.referralCode, style: T.title.fig),
                                  ],
                                ),
                              ),
                              SwButton(
                                'Copy',
                                kind: BtnKind.secondary,
                                compact: true,
                                expand: false,
                                icon: Icons.copy_rounded,
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: s.referralCode),
                                  );
                                  toast(context, 'Code copied');
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SwButton(
                          'Share invite',
                          icon: Icons.ios_share_rounded,
                          onPressed: () => toast(
                            context,
                            'Sharing opens WhatsApp and SMS in the full version',
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text('So far', style: T.heading),
                        const SizedBox(height: 8),
                        InfoRow('Friends who joined', '1'),
                        InfoRow('Earned', mk(2000)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
