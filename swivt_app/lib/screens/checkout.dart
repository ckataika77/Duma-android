import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/slide_confirm.dart';
import '../widgets/ui.dart';
import 'addresses.dart';
import 'order_screen.dart';
import 'payment.dart';
import 'schedule.dart';
import 'security.dart';

/// The last step: where, when, who to call, how to pay, and the total being
/// agreed to.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

/// The line being written in, rather than shown.
enum _Editing { phone, note }

class _CheckoutScreenState extends State<CheckoutScreen> {
  bool _online = false;

  /// Why only cash works here. The API has no way to ask beforehand, so it is
  /// learnt from its refusal.
  String? _cashOnly;
  bool _placing = false;
  _Editing? _editing;
  late final TextEditingController _phone;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    _phone = TextEditingController(text: context.act.phone);
    _note = TextEditingController(text: context.act.note);
  }

  Address? _quotedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = context.store.address;
    if (a == null || a == _quotedFor) return;
    _quotedFor = a;
    context.act.refreshQuote();
  }

  @override
  void dispose() {
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _useMode(Fulfilment mode) async {
    final s = context.act;
    s.setMode(mode);
    // The cart goes back to how it was when the branch doesn't offer it.
    final problem = await s.cartSaved;
    if (problem != null && mounted) toast(context, problem);
  }

  /// Restaurants deliver to an address in the account, so one that is only on
  /// this phone is checked on the map and saved first.
  Future<void> _saveAddress(Address a) => showAddressSheet(
    context,
    editing: Address(
      id: 'a${DateTime.now().millisecondsSinceEpoch}',
      label: 'Home',
      line: a.line,
      area: a.area,
      city: a.city,
      landmark: a.landmark,
      note: a.note,
      at: a.at,
    ),
  );

  Future<void> _pickPay(Fulfilment mode) async {
    final online = await showSwSheet<bool>(
      context,
      builder: (c) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        children: [
          Text('Pay with', style: T.heading),
          const SizedBox(height: 8),
          OptionRow(
            leading: Icons.payments_outlined,
            title: 'Cash',
            subtitle: mode == Fulfilment.pickup
                ? 'Pay when you collect'
                : 'Pay when your food arrives',
            selected: !_online,
            onTap: () => Navigator.pop(c, false),
          ),
          OptionRow(
            leading: Icons.phone_iphone_rounded,
            title: 'Airtel Money or TNM Mpamba',
            subtitle:
                _cashOnly ??
                'Pay within 15 minutes, then it goes to the kitchen',
            selected: _online,
            enabled: _cashOnly == null,
            onTap: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (online != null && mounted) setState(() => _online = online);
  }

  Future<void> _place(int total) async {
    final s = context.act;
    final a = s.address;
    if (!s.phoneVerified && !s.emailVerified) {
      toast(context, 'Confirm your phone or email first');
      return;
    }
    if (s.mode == Fulfilment.delivery) {
      if (a == null) {
        toast(context, 'Add a delivery address first');
        return;
      }
      if (a.apiId == null) {
        await _saveAddress(a);
        return;
      }
      if (!s.delivers) {
        toast(context, '${s.cartRestaurant?.name} doesn’t deliver here');
        return;
      }
    }
    setState(() => _placing = true);
    s.note = _note.text.trim();
    try {
      final online = _online;
      final o = await s.checkout(
        phone: _phone.text.trim(),
        online: online,
        total: total,
      );
      if (!mounted) return;
      final nav = Navigator.of(context);
      if (online) {
        nav.popUntil((route) => route.isFirst);
        goPay(nav, o.reference);
      } else {
        nav.pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => OrderPlacedScreen(o)),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _placing = false;
        if (e is ApiException && e.code.startsWith('online_payment')) {
          _cashOnly = e.message;
          _online = false;
        }
      });
      toast(context, apiErrorText(e));
    }
  }

  /// A line that turns into a field while it is being changed.
  Widget _field(
    _Editing field, {
    required TextEditingController controller,
    required IconData icon,
    required String title,
    required String hint,
    required int most,
    TextInputType? keyboard,
  }) {
    final text = controller.text.trim();
    return _editing == field
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SwField(
              controller: controller,
              hint: hint,
              icon: icon,
              autofocus: true,
              keyboardType: keyboard,
              textInputAction: TextInputAction.done,
              inputFormatters: [LengthLimitingTextInputFormatter(most)],
              onSubmitted: (_) => setState(() => _editing = null),
            ),
          )
        : _Line(
            icon: icon,
            title: title,
            subtitle: text.isEmpty ? null : text,
            action: text.isEmpty ? 'Add' : 'Change',
            onTap: () => setState(() => _editing = field),
          );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final r = s.cartRestaurant;
    if (r == null) return const Scaffold();

    final mode = s.mode;
    final delivery = mode == Fulfilment.delivery;
    final a = s.address;
    final unsaved = a != null && a.apiId == null;
    final total = s.total(mode);
    final when = s.when;

    return Scaffold(
      body: Stack(
        children: [
          BarPage(
            bar: TopBar('Checkout', subtitle: r.name),
            builder: (_, top) => ListView(
              padding: EdgeInsets.fromLTRB(Sw.pad, top + 12, Sw.pad, 140),
              children: [
                SwSegment(
                  options: const ['Delivery', 'Pickup'],
                  index: mode.index,
                  onChanged: (i) => _useMode(Fulfilment.values[i]),
                ),
                if (s.cartProblem != null) ...[
                  const SizedBox(height: 12),
                  Text(s.cartProblem!, style: T.small.tint(Sw.danger)),
                ],
                if (!s.phoneVerified && !s.emailVerified) ...[
                  const SizedBox(height: 16),
                  SwCard(
                    color: Sw.surface2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Confirm your phone or email', style: T.label),
                        const SizedBox(height: 4),
                        Text(
                          'Restaurants need to know they can reach you. We’ll send you a 6-digit code.',
                          style: T.small,
                        ),
                        const SizedBox(height: 12),
                        SwButton(
                          'Confirm now',
                          compact: true,
                          onPressed: () => go(context, const SecurityScreen()),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SwCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        delivery ? 'Deliver to' : 'Pick up from',
                        style: T.heading,
                      ),
                      const SizedBox(height: 4),
                      if (delivery) ...[
                        _Line(
                          icon: Icons.location_on_outlined,
                          title: a?.label ?? 'Add a delivery address',
                          subtitle: a?.full,
                          action: a == null ? 'Add' : 'Change',
                          onTap: () => showAddressPicker(context),
                        ),
                        if (unsaved)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SwButton(
                              'Check and save this address',
                              kind: BtnKind.secondary,
                              compact: true,
                              onPressed: () => _saveAddress(a),
                            ),
                          )
                        else if (!s.delivers)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              '${r.name} doesn’t deliver here. Choose '
                              'another address, or pick it up.',
                              style: T.small.tint(Sw.danger),
                            ),
                          ),
                      ] else
                        _Line(
                          icon: Icons.storefront_outlined,
                          title: r.name,
                          subtitle: '${r.address} · ${r.distanceKm} km away',
                        ),
                      const Hairline(),
                      _Line(
                        icon: Icons.schedule_rounded,
                        title: when != null
                            ? timeLabel(when)
                            : r.open
                            ? 'As soon as possible'
                            : 'Closed until ${r.opens}',
                        subtitle: when == null && r.open ? r.eta : null,
                        action: !r.takesLater && when == null
                            ? null
                            : when == null && !r.open
                            ? 'Pick a time'
                            : 'Change',
                        onTap: !r.takesLater && when == null
                            ? null
                            : () => pickTime(context, r),
                      ),
                      const Hairline(),
                      _field(
                        _Editing.phone,
                        controller: _phone,
                        icon: Icons.call_outlined,
                        title: delivery
                            ? 'Number to call if they can’t find you'
                            : 'Number to call about this order',
                        hint: '+265',
                        most: 32,
                        keyboard: TextInputType.phone,
                      ),
                      const Hairline(),
                      _field(
                        _Editing.note,
                        controller: _note,
                        icon: Icons.notes_rounded,
                        title: 'Note for the restaurant',
                        hint: 'Anything they should know?',
                        most: CartLine.maxNote,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SwCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Payment', style: T.heading),
                      const SizedBox(height: 4),
                      _Line(
                        icon: _online
                            ? Icons.phone_iphone_rounded
                            : Icons.payments_outlined,
                        title: _online ? 'Airtel Money or TNM Mpamba' : 'Cash',
                        subtitle: _online
                            ? 'You pay on the next page'
                            : delivery
                            ? 'Pay when your food arrives'
                            : 'Pay when you collect',
                        action: 'Change',
                        onTap: () => _pickPay(mode),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SwCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Summary', style: T.heading),
                      const SizedBox(height: 8),
                      for (final l in s.cart)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 28,
                                child: Text('${l.qty}×', style: T.small.fig),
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
                      if (delivery)
                        InfoRow(
                          'Delivery fee',
                          s.deliveryFee(mode) == 0
                              ? 'Free'
                              : mk(s.deliveryFee(mode)),
                        ),
                      const Hairline(vertical: 6),
                      InfoRow('Total', mk(total), strong: true),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'You can cancel for free until ${r.name} accepts the order',
                  style: T.meta,
                ),
              ],
            ),
          ),
          BottomCta(
            child: SlideToConfirm(
              // Mobile money is paid on the next page.
              label:
                  '${_online ? 'Slide to payment' : 'Slide to order'} · ${mk(total)}',
              loading: _placing,
              onConfirmed: () => _place(total),
            ),
          ),
        ],
      ),
    );
  }
}

/// One line of a checkout card: what is chosen, and a way to change it.
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Sw.text2),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: T.label),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: T.meta.fig,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (action != null)
              Text(action!, style: T.small.medium.tint(Sw.accentInk)),
          ],
        ),
      ),
    ),
  );
}
