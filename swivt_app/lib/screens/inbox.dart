import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'order_screen.dart';

enum _Group { orders, wallet, offers }

_Group _groupOf(AppNotification n) {
  if (n.orderId != null) return _Group.orders;
  if (n.icon == Icons.account_balance_wallet_outlined) return _Group.wallet;
  return _Group.offers;
}

/// Notifications, laid out like evens: filter pills with counts, rows grouped
/// by when they arrived, unread rows on a filled card, read rows plain.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _Group? _tab;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final all = s.notifications;
    final list = _tab == null
        ? all
        : all.where((n) => _groupOf(n) == _tab).toList();
    int count(_Group g) => all.where((n) => _groupOf(n) == g).length;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = today.subtract(Duration(days: now.weekday - 1));
    final buckets = <String, List<AppNotification>>{};
    for (final n in list) {
      final key = !n.at.isBefore(today)
          ? 'Today'
          : !n.at.isBefore(week)
          ? 'Earlier this week'
          : 'Older';
      buckets.putIfAbsent(key, () => []).add(n);
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              'Notifications',
              badge: s.unread,
              trailing: AnimatedOpacity(
                opacity: s.unread > 0 ? 1 : 0.4,
                duration: Sw.fast,
                child: GestureDetector(
                  onTap: s.unread == 0
                      ? null
                      : () {
                          context.act.markAllRead();
                          toast(context, 'All notifications marked as read');
                        },
                  child: Text(
                    'Mark all read',
                    style: T.small.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(Sw.pad, 14, Sw.pad, 4),
              child: Row(
                spacing: 7,
                children: [
                  CountTab(
                    label: 'All',
                    count: all.length,
                    active: _tab == null,
                    onTap: () => setState(() => _tab = null),
                  ),
                  for (final (g, label) in const [
                    (_Group.orders, 'Orders'),
                    (_Group.wallet, 'Wallet'),
                    (_Group.offers, 'Offers & news'),
                  ])
                    CountTab(
                      label: label,
                      count: count(g),
                      active: _tab == g,
                      onTap: () => setState(() => _tab = g),
                    ),
                ],
              ),
            ),
            Expanded(
              child: buckets.isEmpty
                  ? const Center(
                      child: EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Nothing yet',
                        body:
                            'Order updates, refunds and offers will show up here',
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(Sw.pad, 6, Sw.pad, 32),
                      children: [
                        for (final e in buckets.entries) ...[
                          GroupLabel(e.key),
                          for (final n in e.value) ...[
                            FadeRise(
                              index: list.indexOf(n),
                              child: _NotifRow(n),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotifRow extends StatelessWidget {
  const _NotifRow(this.n);
  final AppNotification n;

  @override
  Widget build(BuildContext context) {
    final unread = !n.read;
    final g = _groupOf(n);
    final badge = switch (g) {
      _Group.orders => Sw.accent,
      _Group.wallet => Sw.success,
      _Group.offers => Sw.star,
    };
    final badgeIcon = switch (g) {
      _Group.orders => Icons.delivery_dining_rounded,
      _Group.wallet => Icons.payments_rounded,
      _Group.offers => Icons.local_offer_rounded,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        context.act.markRead(n);
        if (n.orderId != null) go(context, OrderScreen(orderId: n.orderId!));
      },
      child: AnimatedContainer(
        duration: Sw.fast,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          // Unread rows are filled; read rows go clean.
          color: unread ? Sw.surface1 : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: unread ? Sw.line : Colors.transparent),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Sw.surface2,
                    shape: BoxShape.circle,
                    border: Border.all(color: Sw.line),
                  ),
                  child: Icon(n.icon, size: 18, color: Sw.text2),
                ),
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: badge,
                      shape: BoxShape.circle,
                      border: Border.all(color: Sw.bg, width: 2),
                    ),
                    child: Icon(badgeIcon, size: 10, color: Sw.bg),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.label.copyWith(
                            fontSize: 13.5,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(_when(n.at), style: T.meta.copyWith(fontSize: 11.5)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.small.copyWith(height: 1.45),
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

String _when(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return '${(d.inDays / 7).floor()}w';
}

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = restaurants.where((r) => s.isFavourite(r.id)).toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const TopBar('Favourites'),
            Expanded(
              child: list.isEmpty
                  ? const Center(
                      child: EmptyState(
                        icon: Icons.favorite_border_rounded,
                        title: 'No favourites yet',
                        body: 'Tap the heart on a restaurant to keep it here',
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 32),
                      itemCount: list.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: RestaurantCard(list[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
