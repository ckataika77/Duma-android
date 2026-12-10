import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/locate.dart';
import '../data/fake_data.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import 'account.dart';
import 'cart.dart';
import 'home.dart';
import 'offers.dart';
import 'orders.dart';
import '../widgets/ui.dart';

/// Bottom-of-screen space that clears the floating nav (and the cart bar).
double shellBottomInset(BuildContext context) =>
    MediaQuery.viewPaddingOf(context).bottom +
    (context.store.cartCount > 0 ? 180 : 120);

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.initialTab = 0});
  final int initialTab;

  static ShellScreenState? of(BuildContext context) =>
      context.findAncestorStateOfType<ShellScreenState>();

  @override
  State<ShellScreen> createState() => ShellScreenState();
}

class ShellScreenState extends State<ShellScreen> {
  late int tab = widget.initialTab.clamp(0, _tabs.length - 1);

  @override
  void initState() {
    super.initState();
    _deliverToWhereIAm();
  }

  /// Swaps the demo address for where the phone actually is. An address the
  /// user chose themselves is left alone.
  Future<void> _deliverToWhereIAm() async {
    try {
      final here = await addressHere();
      if (here == null ||
          !mounted ||
          context.store.selectedAddressId != seedAddresses.first.id) {
        return;
      }
      context.act.saveAddress(here);
    } catch (_) {
      // No location, no change: the saved addresses still work.
    }
  }

  /// Tab 0 is Home, 1 Orders, 2 Offers, 3 Account.
  void goTab(int i) => setState(() => tab = i);

  static const _tabs = [
    (Icons.explore_outlined, 'Home'),
    (Icons.receipt_long_outlined, 'Orders'),
    (Icons.local_offer_outlined, 'Offers'),
    (Icons.person_outline_rounded, 'Account'),
  ];

  /// Back on another tab goes Home; back on Home asks before leaving.
  Future<void> _onBack() async {
    if (tab != 0) {
      goTab(0);
      return;
    }
    final leave = await confirmAction(
      context,
      title: 'Leave DumaBuy?',
      body:
          'Your cart and any order you\'re tracking stay here for when you come back.',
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
                OrdersScreen(),
                OffersScreen(),
                AccountScreen(),
              ],
            ),
            Positioned(
              left: 16,
              right: 16,
              // Float just above the gesture bar; 22 on phones without one.
              bottom: inset > 14 ? inset + 8 : 22,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSize(
                    duration: Sw.med,
                    curve: Sw.ease,
                    child: s.cartCount > 0 && tab == 0
                        ? const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: CartBar(),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  Center(
                    child: _PillNav(
                      tab: tab,
                      onTap: goTab,
                      badges: [0, s.activeOrders.length, 0, 0],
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
