import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'account.dart';
import 'earnings.dart';
import 'home.dart';
import 'job.dart';
import 'jobs.dart';

double shellBottomInset(BuildContext context) =>
    MediaQuery.viewPaddingOf(context).bottom + 120;

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  static ShellScreenState? of(BuildContext context) =>
      context.findAncestorStateOfType<ShellScreenState>();

  @override
  State<ShellScreen> createState() => ShellScreenState();
}

class ShellScreenState extends State<ShellScreen> {
  int tab = 0;

  void goTab(int i) => setState(() => tab = i);

  static const _tabs = [
    (Icons.near_me_outlined, 'Ride'),
    (Icons.receipt_long_outlined, 'Jobs'),
    (Icons.account_balance_wallet_outlined, 'Earnings'),
    (Icons.person_outline_rounded, 'Account'),
  ];

  /// Back on another tab goes to Ride; back on Ride asks before leaving.
  Future<void> _onBack() async {
    if (tab != 0) {
      goTab(0);
      return;
    }
    final s = context.act;
    final leave = await confirmAction(
      context,
      title: 'Leave DumaBuy Rider?',
      body: s.job != null
          ? 'You have a job in progress. It stays open, but keep the app handy so the customer can reach you.'
          : s.online
          ? "You'll stay online, but new orders only reach you while the app is open."
          : "You're offline, so no orders will come in.",
      confirmLabel: 'Leave',
      cancelLabel: 'Stay',
      icon: Icons.logout_rounded,
    );
    if (leave) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            IndexedStack(
              index: tab,
              children: const [
                HomeScreen(),
                JobsScreen(),
                EarningsScreen(),
                AccountScreen(),
              ],
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: inset > 14 ? inset + 8 : 22,
              child: Center(
                child: _PillNav(tab: tab, onTap: goTab, badges: [0, 0, 0, 0]),
              ),
            ),
            // An order request sits above every tab: it can't wait.
            if (s.offer != null)
              Positioned.fill(child: OfferOverlay(job: s.offer!)),
          ],
        ),
      ),
    );
  }
}

/// The evens bottom nav: a centred, frosted, floating pill. The active tab is
/// filled with the accent and its label grows in; the others are icons only.
class _PillNav extends StatelessWidget {
  const _PillNav({
    required this.tab,
    required this.onTap,
    required this.badges,
  });
  final int tab;
  final ValueChanged<int> onTap;
  final List<int> badges;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Sw.bg.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Sw.lineStrong),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < ShellScreenState._tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _NavItem(
                    icon: ShellScreenState._tabs[i].$1,
                    label: ShellScreenState._tabs[i].$2,
                    active: i == tab,
                    showLabel: i == tab,
                    badge: badges[i],
                    onTap: () {
                      if (i != tab) HapticFeedback.selectionClick();
                      onTap(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.showLabel,
    required this.badge,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool active;
  final bool showLabel;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Sw.onAccent : Sw.text.withValues(alpha: 0.78);
    Widget iconW = Icon(icon, size: 19, color: fg);
    if (badge > 0) {
      iconW = SizedBox(
        width: 22,
        height: 22,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            iconW,
            Positioned(
              top: -4,
              right: -6,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: Sw.danger,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Sw.bg, width: 1.2),
                ),
                alignment: Alignment.center,
                child: Text(
                  badge > 99 ? '99+' : '$badge',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      button: true,
      selected: active,
      label: badge > 0 ? '$label, $badge new' : label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        triggerMode: TooltipTriggerMode.longPress,
        child: PressScale(
          scale: 0.92,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: AnimatedContainer(
                duration: Sw.med,
                curve: Curves.easeInOutCubic,
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: active ? 14 : 12),
                decoration: BoxDecoration(
                  color: active ? Sw.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    iconW,
                    AnimatedSize(
                      duration: Sw.med,
                      curve: Curves.easeInOutCubic,
                      child: showLabel
                          ? Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                label,
                                style: T.small.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2,
                                  color: fg,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The incoming order request: what it pays, where it goes, 30 seconds to decide.
class OfferOverlay extends StatelessWidget {
  const OfferOverlay({super.key, required this.job});
  final Job job;

  Future<void> _decline(BuildContext context) async {
    final s = context.act;
    final reason = await showSwSheet<String>(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Why are you declining?', style: T.heading),
            const SizedBox(height: 4),
            Text(
              'It helps us send you better orders. Declines count toward your acceptance rate',
              style: T.meta,
            ),
            const SizedBox(height: 12),
            for (final r in declineReasons)
              OptionRow(
                title: r,
                selected: false,
                onTap: () => Navigator.pop(c, r),
              ),
          ],
        ),
      ),
    );
    if (reason == null) return;
    s.declineOffer(reason);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final left = s.offerLeft;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: Sw.scrim,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FadeRise(
          child: Container(
            width: double.infinity,
            margin: EdgeInsets.fromLTRB(12, 0, 12, bottom + 12),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Sw.surface1,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Sw.lineStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('New order', style: T.small),
                    const Spacer(),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: left / Rules.offerSeconds,
                            strokeWidth: 3,
                            backgroundColor: Sw.surface3,
                            color: left <= 10 ? Sw.danger : Sw.accent,
                          ),
                          Text('$left', style: T.meta.tint(Sw.text).fig),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(mk(job.pay), style: T.display.copyWith(fontSize: 40).fig),
                Text(
                  job.tip > 0
                      ? 'Includes a ${mk(job.tip)} tip'
                      : '${job.km.toStringAsFixed(1)} km in total',
                  style: T.small.fig,
                ),
                const SizedBox(height: 20),
                _Leg(
                  icon: Icons.storefront_rounded,
                  title: job.restaurant.name,
                  sub:
                      '${job.restaurant.area} · ${job.pickupKm.toStringAsFixed(1)} km from you',
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 15),
                  child: Container(width: 2, height: 16, color: Sw.lineStrong),
                ),
                _Leg(
                  icon: Icons.home_rounded,
                  title: job.customer.area,
                  sub:
                      '${job.dropKm.toStringAsFixed(1)} km from the restaurant',
                  home: true,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Tag(
                      '${job.itemCount} ${job.itemCount == 1 ? 'item' : 'items'}',
                    ),
                    if (job.cash)
                      _Tag('Collect ${mk(job.orderTotal)} cash', strong: true)
                    else
                      const _Tag('Paid online'),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    // Decline takes the width its label needs; Accept gets
                    // the rest, so neither label is ever cut off.
                    SwButton(
                      'Decline',
                      kind: BtnKind.secondary,
                      expand: false,
                      onPressed: () => _decline(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SwButton(
                        'Accept',
                        onPressed: () {
                          context.act.acceptOffer();
                          go(context, const JobScreen());
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Leg extends StatelessWidget {
  const _Leg({
    required this.icon,
    required this.title,
    required this.sub,
    this.home = false,
  });
  final IconData icon;
  final String title;
  final String sub;
  final bool home;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: home ? Sw.text : Sw.surface3,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: home ? Sw.bg : Sw.text),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: T.label),
            Text(sub, style: T.meta.fig),
          ],
        ),
      ),
    ],
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.strong = false});
  final String text;
  final bool strong;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: strong ? Sw.star.withValues(alpha: 0.12) : Sw.surface2,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: strong ? Sw.star.withValues(alpha: 0.3) : Sw.line,
      ),
    ),
    child: Text(text, style: T.meta.tint(strong ? Sw.star : Sw.text2).fig),
  );
}
