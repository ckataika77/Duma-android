import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/map.dart';
import '../widgets/slide.dart';
import '../widgets/ui.dart';
import 'account.dart';
import 'earnings.dart';
import 'job.dart';
import 'performance.dart';
import 'shell.dart';

/// Hours and minutes: `3 h 25 min`.
String hm(int seconds) {
  final h = seconds ~/ 3600;
  final m = seconds % 3600 ~/ 60;
  return h > 0 ? '$h h $m min' : '$m min';
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _toggle(BuildContext context, bool on) async {
    final s = context.act;
    if (!on) {
      final err = s.goOffline();
      if (err != null) toast(context, err);
      return;
    }
    var err = s.goOnline();
    if (err == 'location') {
      final ok = await confirmAction(
        context,
        title: 'Allow location while online?',
        body:
            'DumaBuy sends you orders near you and shows customers where their food is. Your location is only shared while you\'re online.',
        confirmLabel: 'Allow',
        cancelLabel: 'Not now',
      );
      if (!ok || !context.mounted) return;
      s.allowLocation();
      err = s.goOnline();
    }
    if (err != null && context.mounted) toast(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final top = MediaQuery.paddingOf(context).top;
    final job = s.job;

    return StatusScrim(
      child: ListView(
        padding: EdgeInsets.only(bottom: shellBottomInset(context)),
        children: [
          // The map is the moment: the rider's patch of Lilongwe.
          SizedBox(
            height: 300 + top,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedOpacity(
                    duration: Sw.slow,
                    opacity: s.online ? 1 : 0.45,
                    child: const MapArt(pinOnly: true, pickupLeg: true),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Sw.bg.withValues(alpha: 0), Sw.bg],
                        stops: const [0.55, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: top + 12,
                  left: Sw.pad,
                  right: Sw.pad,
                  child: Row(
                    children: [
                      _OnlinePill(
                        online: s.online,
                        onChanged: (v) => _toggle(context, v),
                      ),
                      const Spacer(),
                      RoundIcon(
                        Icons.notifications_none_rounded,
                        dot: s.unread > 0,
                        tooltip: 'Notifications',
                        onTap: () => go(context, const NoticesScreen()),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: Sw.pad,
                  right: Sw.pad,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job != null
                            ? job.stage.label
                            : s.online
                            ? 'Looking for orders'
                            : 'You\'re offline',
                        style: T.display,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        job != null
                            ? '${job.id} · ${job.restaurant.name}'
                            : s.online
                            ? 'Near ${s.area}. Lunch orders peak from 12:00 to 14:00'
                            : 'Go online to get orders near ${s.area}',
                        style: T.small,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                if (job != null)
                  _ActiveJobCard(job)
                else if (!s.online)
                  SwButton(
                    'Go online',
                    onPressed: () => _toggle(context, true),
                  ),
                if (s.overCashLimit) ...[
                  const SizedBox(height: 12),
                  SwCard(
                    onTap: () =>
                        go(context, const EarningsScreen(standalone: true)),
                    child: Row(
                      children: [
                        Icon(Icons.payments_outlined, color: Sw.star, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('No cash orders for now', style: T.label),
                              Text(
                                'You hold ${mk(s.cashInHand)}. Deposit to get cash orders again',
                                style: T.meta.fig,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: Sw.text3),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Row(
                  children: [
                    Text('TODAY', style: T.caps),
                    const Spacer(),
                    Text(weekday(DateTime.now()), style: T.meta),
                  ],
                ),
                const SizedBox(height: 12),
                SwCard(
                  onTap: () => ShellScreen.of(context)?.goTab(2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Earned', style: T.meta),
                      const SizedBox(height: 4),
                      Text(mk(s.earnedToday), style: T.title.fig),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _Stat('${s.deliveredToday}', 'deliveries'),
                          _Stat(hm(s.onlineSecondsToday), 'online'),
                          _Stat('${s.kmToday.toStringAsFixed(1)} km', 'ridden'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SwCard(
                          onTap: () => go(context, const PerformanceScreen()),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Rating', style: T.meta),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    s.rating.toStringAsFixed(1),
                                    style: T.heading.fig,
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.star_rounded,
                                    size: 16,
                                    color: Sw.star,
                                  ),
                                ],
                              ),
                              Text(
                                '${s.ratingCount} ratings',
                                style: T.meta.fig,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SwCard(
                          onTap: () => go(context, const PerformanceScreen()),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Acceptance', style: T.meta),
                              const SizedBox(height: 4),
                              Text(
                                '${(s.acceptance * 100).round()}%',
                                style: T.heading.fig.tint(
                                  s.acceptance < 0.8 ? Sw.danger : Sw.text,
                                ),
                              ),
                              Text('Keep it above 80%', style: T.meta),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OnlinePill extends StatelessWidget {
  const _OnlinePill({required this.online, required this.onChanged});
  final bool online;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: online,
      label: 'Online',
      child: GestureDetector(
        onTap: () => onChanged(!online),
        child: AnimatedContainer(
          duration: Sw.med,
          curve: Sw.ease,
          height: 44,
          padding: const EdgeInsets.only(left: 14, right: 6),
          decoration: BoxDecoration(
            color: Sw.surface2,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: online ? Sw.accent.withValues(alpha: 0.4) : Sw.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: Sw.med,
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: online ? Sw.accent : Sw.text4,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(online ? 'Online' : 'Offline', style: T.label),
              const SizedBox(width: 4),
              Transform.scale(
                scale: 0.8,
                child: Switch(value: online, onChanged: onChanged),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: T.label.fig),
        Text(label, style: T.meta),
      ],
    ),
  );
}

class _ActiveJobCard extends StatelessWidget {
  const _ActiveJobCard(this.job);
  final Job job;

  @override
  Widget build(BuildContext context) {
    final stepProgress =
        (job.stage.index +
            (job.stage == JobStage.toRestaurant ||
                    job.stage == JobStage.toCustomer
                ? job.travel
                : 0)) /
        4;
    return SwCard(
      onTap: () => go(context, const JobScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  job.stage.beforePickup
                      ? job.restaurant.name
                      : job.customer.name,
                  style: T.label,
                ),
              ),
              Text(mk(job.pay), style: T.label.fig),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            job.stage.beforePickup
                ? job.restaurant.address
                : job.customer.address,
            style: T.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),
          RouteMark(progress: stepProgress, width: double.infinity),
          const SizedBox(height: 14),
          SwButton(
            'Open job',
            kind: BtnKind.secondary,
            compact: true,
            onPressed: () => go(context, const JobScreen()),
          ),
        ],
      ),
    );
  }
}
