import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/ui.dart';
import 'account.dart';
import 'chat.dart';

/// Deliveries a rider aims for in a week. Demo value until ops sets goals.
const weeklyGoal = 40;

/// Figures derived from the job history. The history in this build has no
/// timestamps per stage, so trip time is estimated from distance: a few
/// minutes at the kitchen plus three to four minutes a kilometre.
extension RiderStats on RiderStore {
  List<Job> get deliveredThisWeek {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return history
        .where(
          (j) => j.stage == JobStage.delivered && j.offeredAt.isAfter(since),
        )
        .toList();
  }

  int _tripMinutes(Job j) => (8 + j.km * 3.6).round();

  int get avgTripMinutes {
    final w = deliveredThisWeek;
    if (w.isEmpty) return 0;
    return (w.fold(0, (a, j) => a + _tripMinutes(j)) / w.length).round();
  }

  /// Share of this week's trips that took 30 minutes or less.
  double get onTimeRate {
    final w = deliveredThisWeek;
    if (w.isEmpty) return 1;
    return w.where((j) => _tripMinutes(j) <= 30).length / w.length;
  }
}

String _pct(double v) => '${(v * 100).round()}%';

// ───────────────────────────────────────────────────────────── Performance

class PerformanceScreen extends StatelessWidget {
  const PerformanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final trips = s.deliveredThisWeek.length;
    final left = (weeklyGoal - trips).clamp(0, weeklyGoal);
    // Star split shaped by the rating; demo numbers until reviews are real.
    final five = (s.ratingCount * (s.rating - 3.6) / 1.4).round().clamp(
      0,
      s.ratingCount,
    );
    final four = ((s.ratingCount - five) * 0.7).round();
    final three = ((s.ratingCount - five - four) * 0.7).round();
    final low = s.ratingCount - five - four - three;
    final split = [('5', five), ('4', four), ('3', three), ('1–2', low)];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Performance', subtitle: 'Last 7 days'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 12, Sw.pad, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // The one big figure: what customers think of the ride.
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              s.rating.toStringAsFixed(1),
                              style: T.display.fig.copyWith(
                                fontSize: 56,
                                height: 1,
                                letterSpacing: -2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Icon(
                                Icons.star_rounded,
                                size: 28,
                                color: Sw.star,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Customer rating from ${s.ratingCount} deliveries',
                          style: T.small.fig,
                        ),
                        const SizedBox(height: 24),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.7,
                          children: [
                            _Stat('Accepted', _pct(s.acceptance)),
                            _Stat('On time', _pct(s.onTimeRate)),
                            _Stat('Trips this week', '$trips'),
                            _Stat(
                              'Average trip',
                              s.avgTripMinutes == 0
                                  ? '–'
                                  : '${s.avgTripMinutes} min',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SwCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text('Weekly goal', style: T.label),
                                  ),
                                  Text(
                                    '$trips of $weeklyGoal',
                                    style: T.small.fig.tint(Sw.text),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              RouteMark(
                                progress: (trips / weeklyGoal).clamp(0, 1),
                                width: double.infinity,
                                thickness: 3,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                left == 0
                                    ? 'Goal reached this week'
                                    : '$left more ${left == 1 ? 'delivery' : 'deliveries'} to reach it',
                                style: T.meta.fig,
                              ),
                            ],
                          ),
                        ),
                        const GroupLabel('Ratings'),
                        SwCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            spacing: 12,
                            children: [
                              for (final (stars, n) in split)
                                _RatingBar(stars, n, s.ratingCount),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Acceptance counts offers you took out of offers you got. On time means 30 minutes or less from accepting to handover.',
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
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => SwCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: T.meta),
        Text(value, style: T.title.fig),
      ],
    ),
  );
}

class _RatingBar extends StatelessWidget {
  const _RatingBar(this.stars, this.n, this.total);
  final String stars;
  final int n;
  final int total;
  @override
  Widget build(BuildContext context) {
    final f = total == 0 ? 0.0 : n / total;
    return Row(
      children: [
        SizedBox(
          width: 36,
          child: Row(
            children: [
              Text(stars, style: T.meta.fig.tint(Sw.text2)),
              const SizedBox(width: 2),
              Icon(Icons.star_rounded, size: 12, color: Sw.text3),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: f,
              minHeight: 4,
              color: stars == '5' ? Sw.accent : Sw.text3,
              backgroundColor: Sw.surface3,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 36,
          child: Text('$n', textAlign: TextAlign.right, style: T.meta.fig),
        ),
      ],
    );
  }
}

// ───────────────────────────────────────────────────────────── Safety

const _issues = [
  (Icons.car_crash_outlined, 'Road accident'),
  (Icons.wrong_location_outlined, 'Unsafe drop-off'),
  (Icons.person_off_outlined, 'Customer behaviour'),
  (Icons.storefront_outlined, 'Restaurant concern'),
];

/// Help first, then a short report that goes to rider support with the
/// current order attached.
class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key});
  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  int? _issue;
  final _details = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  void _support() => go(
    context,
    const ChatScreen(
      threadId: 'support',
      title: 'Rider support',
      subtitle: 'Safety reports go to the top of the queue',
      quickReplies: ['I\'m safe now', 'I need someone to call me'],
    ),
  );

  void _send() {
    final text = _details.text.trim();
    if (_issue == null) {
      setState(() => _error = 'Choose what happened');
      return;
    }
    if (text.length < 10) {
      setState(() => _error = 'Add a few words about what happened');
      return;
    }
    final job = context.act.job;
    context.act.send(
      'support',
      'Safety report · ${_issues[_issue!].$2}'
          '${job != null ? ' · order ${job.id}' : ''}\n$text',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    _details.clear();
    setState(() => _issue = null);
    toast(context, 'Report sent to rider support');
    _support();
  }

  @override
  Widget build(BuildContext context) {
    final job = context.store.job;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Safety'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwCard(
                          padding: const EdgeInsets.all(20),
                          color: Sw.danger.withValues(alpha: 0.1),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.health_and_safety_outlined,
                                size: 28,
                                color: Sw.danger,
                              ),
                              const SizedBox(height: 12),
                              Text('In danger right now?', style: T.heading),
                              const SizedBox(height: 6),
                              Text(
                                'Stop somewhere safe first. Then call local emergency services, and message support so we can help with the order.',
                                style: T.small,
                              ),
                              const SizedBox(height: 16),
                              SwButton(
                                'Message rider support',
                                icon: Icons.support_agent_rounded,
                                kind: BtnKind.secondary,
                                compact: true,
                                onPressed: _support,
                              ),
                            ],
                          ),
                        ),
                        const GroupLabel('Report a problem'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < _issues.length; i++)
                              SwChip(
                                _issues[i].$2,
                                icon: _issues[i].$1,
                                selected: _issue == i,
                                onTap: () => setState(() {
                                  _issue = i;
                                  _error = null;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SwField(
                          controller: _details,
                          hint: 'What happened, and where',
                          maxLines: 4,
                          errorText: _error,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                        ),
                        if (job != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Order ${job.id} is attached',
                            style: T.meta.fig,
                          ),
                        ],
                        const SizedBox(height: 16),
                        SwButton(
                          'Send report',
                          icon: Icons.arrow_forward_rounded,
                          iconAfter: true,
                          onPressed: _send,
                        ),
                        const SizedBox(height: 24),
                        SwCard(
                          padding: EdgeInsets.zero,
                          onTap: () => go(context, const RulesScreen()),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.menu_book_outlined,
                                  size: 20,
                                  color: Sw.text2,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Safety and cash rules',
                                    style: T.label.copyWith(fontSize: 14),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Sw.text3,
                                ),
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
      ),
    );
  }
}
