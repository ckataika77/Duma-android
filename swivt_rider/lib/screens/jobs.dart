import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/ui.dart';
import 'shell.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  int _range = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final now = DateTime.now();
    final list = s.history.where((j) {
      final days = DateTime(now.year, now.month, now.day)
          .difference(
            DateTime(j.offeredAt.year, j.offeredAt.month, j.offeredAt.day),
          )
          .inDays;
      return switch (_range) {
        0 => days == 0,
        1 => days < 7,
        _ => true,
      };
    }).toList();
    final delivered = list.where((j) => j.stage == JobStage.delivered);
    final earned = delivered.fold(0, (a, j) => a + j.pay);

    // Group by day, newest first.
    final groups = <DateTime, List<Job>>{};
    for (final j in list) {
      groups
          .putIfAbsent(
            DateTime(j.offeredAt.year, j.offeredAt.month, j.offeredAt.day),
            () => [],
          )
          .add(j);
    }

    return FrostPage(
      bottom: shellBottomInset(context),
      header: Center(
        child: Text('Jobs', style: T.heading.copyWith(letterSpacing: -0.35)),
      ),
      children: [
        SwSegment(
          options: const ['Today', 'This week', 'All'],
          index: _range,
          onChanged: (i) => setState(() => _range = i),
        ),
        const SizedBox(height: 16),
        Text(
          '${delivered.length} delivered · ${mk(earned)}',
          style: T.small.fig,
        ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No jobs yet',
              body: 'Jobs you finish show up here with what they paid',
            ),
          ),
        for (final e in groups.entries) ...[
          const SizedBox(height: 24),
          Text(dayLabel(e.key).toUpperCase(), style: T.caps),
          const SizedBox(height: 4),
          for (final j in e.value) _JobRow(j),
        ],
      ],
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow(this.j);
  final Job j;

  @override
  Widget build(BuildContext context) {
    final cancelled = j.stage == JobStage.cancelled;
    return InkWell(
      onTap: () => go(context, JobDetailScreen(job: j)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            PlateArt(
              kind: j.items.first.kind,
              seed: j.id.hashCode,
              width: 44,
              height: 44,
              radius: 10,
              dim: cancelled,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(j.restaurant.name, style: T.label.regular),
                  const SizedBox(height: 2),
                  Text(
                    cancelled
                        ? 'Cancelled · ${clock(j.offeredAt)}'
                        : '${clock(j.offeredAt)} · to ${j.dropShort}',
                    style: T.meta.fig,
                  ),
                ],
              ),
            ),
            Text(
              cancelled ? mk(0) : mk(j.pay),
              style: T.label.fig.tint(cancelled ? Sw.text3 : Sw.text),
            ),
          ],
        ),
      ),
    );
  }
}

class JobDetailScreen extends StatelessWidget {
  const JobDetailScreen({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final j = job;
    final cancelled = j.stage == JobStage.cancelled;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TopBar(
              j.id,
              subtitle: '${dayLabel(j.offeredAt)} · ${clock(j.offeredAt)}',
            ),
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                cancelled ? 'Cancelled' : mk(j.pay),
                                style: T.display.fig,
                              ),
                            ),
                            StatusPill(
                              cancelled ? 'Cancelled' : 'Delivered',
                              tone: cancelled ? PillTone.bad : PillTone.done,
                            ),
                          ],
                        ),
                        if (cancelled && j.cancelReason != null) ...[
                          const SizedBox(height: 4),
                          Text(j.cancelReason!, style: T.small),
                        ],
                        const SizedBox(height: 24),
                        _Stop(
                          icon: Icons.storefront_rounded,
                          title: j.restaurant.name,
                          sub: '${j.restaurant.address}, ${j.restaurant.area}',
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 15),
                          child: Container(
                            width: 2,
                            height: 20,
                            color: Sw.lineStrong,
                          ),
                        ),
                        _Stop(
                          icon: Icons.home_rounded,
                          title: j.customer.name,
                          sub: '${j.customer.address}, ${j.customer.area}',
                          home: true,
                        ),
                        const SizedBox(height: 24),
                        Text('TRIP', style: T.caps),
                        const SizedBox(height: 4),
                        InfoRow('Distance', '${j.km.toStringAsFixed(1)} km'),
                        if (!cancelled)
                          InfoRow('Time', '${j.took.inMinutes} min'),
                        InfoRow(
                          'Payment',
                          j.cash ? 'Cash · ${mk(j.orderTotal)}' : 'Paid online',
                        ),
                        if (j.customerRating != null)
                          InfoRow(
                            'Customer rating',
                            '${j.customerRating} of 5',
                          ),
                        if (!cancelled) ...[
                          const SizedBox(height: 24),
                          Text('PAY', style: T.caps),
                          const SizedBox(height: 4),
                          InfoRow('Base', mk(j.basePay)),
                          InfoRow('Distance', mk(j.distancePay)),
                          if (j.tip > 0)
                            InfoRow('Tip', mk(j.tip), valueColor: Sw.success),
                          InfoRow('Total', mk(j.pay), strong: true),
                        ],
                        const SizedBox(height: 24),
                        Text('ITEMS', style: T.caps),
                        const SizedBox(height: 4),
                        for (final i in j.items)
                          InfoRow('${i.qty}× ${i.name}', ''),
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

class _Stop extends StatelessWidget {
  const _Stop({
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
            Text(sub, style: T.meta),
          ],
        ),
      ),
    ],
  );
}
