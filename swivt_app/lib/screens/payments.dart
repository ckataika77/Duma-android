import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';

/// Add a mobile money number. Returns the saved method, or null.
Future<SavedPay?> showMobileMoneySheet(BuildContext context) {
  return showSwSheet<SavedPay>(context, builder: (_) => const _MoMoSheet());
}

class _MoMoSheet extends StatefulWidget {
  const _MoMoSheet();
  @override
  State<_MoMoSheet> createState() => _MoMoSheetState();
}

class _MoMoSheetState extends State<_MoMoSheet> {
  PayMethod _method = PayMethod.airtel;
  final _ctrl = TextEditingController();
  String? _saveError;

  String get _digits => _ctrl.text;
  List<String> get _prefixes =>
      _method == PayMethod.airtel ? const ['99', '98'] : const ['88', '89'];
  bool get _prefixOk => _prefixes.any(_digits.startsWith);
  bool get _valid => _digits.length == 9 && _prefixOk;

  String? get _error {
    if (_saveError != null) return _saveError;
    if (_digits.length >= 2 && !_prefixOk) {
      return '${_method.label} numbers start with ${_prefixes.join(' or ')}';
    }
    return null;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final s = context.act;
    final number = phoneFormat(_digits);
    final err = s.addMobileMoney(_method, number);
    if (err != null) {
      setState(() => _saveError = err);
      return;
    }
    Navigator.pop(
      context,
      s.payMethods.lastWhere((p) => p.number == number && p.method == _method),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
      children: [
        Text('Add mobile money', style: T.heading),
        const SizedBox(height: 4),
        Text(
          'Checkout sends a payment request to this number. You approve it with your PIN',
          style: T.meta,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final m in const [PayMethod.airtel, PayMethod.mpamba])
              SwChip(
                m.label,
                selected: _method == m,
                onTap: () => setState(() {
                  _method = m;
                  _saveError = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SwField(
          controller: _ctrl,
          autofocus: true,
          hint: _method == PayMethod.airtel ? '99 123 4567' : '88 123 4567',
          prefix: Padding(
            padding: const EdgeInsets.only(left: 18, right: 6),
            child: Center(
              widthFactor: 1,
              child: Text('+265', style: T.label.regular.fig.tint(Sw.text2)),
            ),
          ),
          keyboardType: TextInputType.phone,
          errorText: _error,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(9),
          ],
          onChanged: (_) => setState(() => _saveError = null),
          onSubmitted: (_) => _valid ? _save() : null,
        ),
        const SizedBox(height: 20),
        SwButton('Save number', onPressed: _valid ? _save : null),
      ],
    );
  }
}

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TopBar('Payment methods'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      if (s.payMethods.isEmpty)
                        const EmptyState(
                          icon: Icons.credit_card_rounded,
                          title: 'Nothing saved yet',
                          body:
                              'Save your Airtel Money or Mpamba number so checkout takes one tap',
                        )
                      else ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Sw.pad,
                            4,
                            Sw.pad,
                            12,
                          ),
                          child: Text(
                            'Tap a method to use it first at checkout',
                            style: T.meta,
                          ),
                        ),
                        for (final p in s.payMethods)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              Sw.pad,
                              0,
                              Sw.pad,
                              10,
                            ),
                            child: _MethodCard(p),
                          ),
                      ],
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Sw.pad,
                          8,
                          Sw.pad,
                          0,
                        ),
                        child: Text(
                          'Your Swivt wallet and cash on delivery are always available at checkout.',
                          style: T.meta,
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
              'Add mobile money',
              icon: Icons.add_rounded,
              onPressed: () => showMobileMoneySheet(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard(this.p);
  final SavedPay p;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final preferred = s.preferredPayId == p.id;
    return SwCard(
      onTap: () => context.act.setPreferredPay(p.id),
      child: Row(
        children: [
          SelectMark(selected: preferred),
          const SizedBox(width: 12),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Sw.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(p.method.icon, size: 18, color: Sw.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, style: T.label),
                const SizedBox(height: 2),
                Text(p.detail, style: T.small.fig),
                if (preferred) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Used first at checkout',
                    style: T.meta.medium.tint(Sw.accentInk),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: Sw.text2,
            ),
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Remove ${p.title}?',
                body: '${p.detail} won\'t be offered at checkout any more.',
                confirmLabel: 'Remove',
                danger: true,
              );
              if (ok && context.mounted) context.act.removePayMethod(p.id);
            },
          ),
        ],
      ),
    );
  }
}
