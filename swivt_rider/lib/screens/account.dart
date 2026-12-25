import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'chat.dart';
import 'entry.dart';
import 'shell.dart';
import 'performance.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  Future<void> _area(BuildContext context) async {
    final s = context.act;
    final a = await showSwSheet<String>(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Where you ride', style: T.heading),
            const SizedBox(height: 4),
            Text('Orders come from around this area first', style: T.meta),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in lilongweAreas)
                  SwChip(
                    a,
                    selected: s.area == a,
                    onTap: () => Navigator.pop(c, a),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (a == null) return;
    s.setArea(a);
  }

  Future<void> _language(BuildContext context) async {
    final s = context.act;
    await showSwSheet(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Language', style: T.heading),
            const SizedBox(height: 8),
            for (final l in const ['English', 'Chichewa'])
              OptionRow(
                title: l,
                subtitle: l == 'Chichewa'
                    ? 'Text stays in English in this preview'
                    : null,
                selected: s.language == l,
                onTap: () {
                  s.setLanguage(l);
                  Navigator.pop(c);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final docIssue = s.docs.where((d) => d.status != DocStatus.verified).length;

    return FrostPage(
      bottom: shellBottomInset(context),
      gap: 10,
      header: Center(
        child: Text('Account', style: T.heading.copyWith(letterSpacing: -0.35)),
      ),
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Sw.accent, width: 2),
            ),
            child: Initials(s.name, size: 88),
          ),
        ),
        const SizedBox(height: 16),
        Center(child: Text(s.name, style: T.title.copyWith(fontSize: 24))),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.star_rounded, size: 14, color: Sw.star),
            const SizedBox(width: 4),
            Text(
              '${s.rating.toStringAsFixed(1)} (${s.ratingCount}) · ${s.phone}',
              style: T.small.fig.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
        ),
        const SizedBox(height: 24),
        ShineCard(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Sw.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(s.vehicle.icon, size: 20, color: Sw.accentInk),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.vehicle.label, style: T.label),
                    Text(s.plate, style: T.meta.fig),
                  ],
                ),
              ),
              Text('ID ${s.nationalId}', style: T.meta.fig),
            ],
          ),
        ),
        const GroupLabel('Riding'),
        _Group([
          _Row(
            Icons.insights_rounded,
            'Performance',
            value: '${(s.acceptance * 100).round()}% accepted',
            onTap: () => go(context, const PerformanceScreen()),
          ),
          _Row(
            Icons.location_on_outlined,
            'Where you ride',
            value: s.area,
            onTap: () => _area(context),
          ),
          _Row(
            Icons.badge_outlined,
            'Documents',
            value: docIssue > 0 ? '$docIssue to renew' : 'All verified',
            warn: docIssue > 0,
            onTap: () => go(context, const DocumentsScreen()),
          ),
          _Row(
            Icons.phone_android_rounded,
            'Payouts',
            value: s.payoutTo.label,
            onTap: () async {
              final p = await showSwSheet<Payout>(
                context,
                builder: (c) => Padding(
                  padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Get paid to', style: T.heading),
                      const SizedBox(height: 4),
                      Text(s.phone, style: T.meta.fig),
                      const SizedBox(height: 8),
                      for (final p in Payout.values)
                        OptionRow(
                          leading: Icons.phone_android_rounded,
                          title: p.label,
                          selected: s.payoutTo == p,
                          onTap: () => Navigator.pop(c, p),
                        ),
                    ],
                  ),
                ),
              );
              if (p == null) return;
              s.setPayout(p);
            },
          ),
        ]),
        const GroupLabel('Settings'),
        _Group([
          _Row(
            Icons.notifications_none_rounded,
            'Notifications',
            value: s.unread > 0 ? '${s.unread} new' : null,
            onTap: () => go(context, const NoticesScreen()),
          ),
          _Row(
            Icons.contrast_rounded,
            'Appearance',
            value: _themeLabel(s.themeMode),
            onTap: () => _appearance(context),
          ),
          if (kTranslations)
            _Row(
              Icons.translate_rounded,
              'Language',
              value: s.language,
              onTap: () => _language(context),
            ),
        ]),
        const GroupLabel('Help'),
        _Group([
          _Row(
            Icons.support_agent_rounded,
            'Rider support',
            onTap: () => go(
              context,
              const ChatScreen(
                threadId: 'support',
                title: 'Rider support',
                subtitle: 'Usually replies in 2 minutes',
                quickReplies: [
                  'Payout not received',
                  'Problem with an order',
                  'Update my documents',
                ],
              ),
            ),
          ),
          _Row(
            Icons.health_and_safety_outlined,
            'Safety',
            value: 'Report a problem',
            onTap: () => go(context, const SafetyScreen()),
          ),
        ]),
        const SizedBox(height: 32),
        SwButton(
          'Sign out',
          icon: Icons.logout_rounded,
          kind: BtnKind.danger,
          onPressed: () async {
            if (s.job != null) {
              toast(context, 'Finish your current job first');
              return;
            }
            final ok = await confirmAction(
              context,
              title: 'Sign out?',
              body: 'You\'ll go offline and stop getting orders.',
              confirmLabel: 'Sign out',
              danger: true,
            );
            if (!ok || !context.mounted) return;
            context.act.signOut();
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const WelcomeScreen()),
              (_) => false,
            );
          },
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'DumaBuy Rider 1.0.0 · UI preview with demo data',
            style: T.meta,
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.rows);
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => SwCard(
    padding: EdgeInsets.zero,
    radius: 20,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: Sw.line, indent: 60),
          rows[i],
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(
    this.icon,
    this.label, {
    this.value,
    this.warn = false,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String? value;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: SizedBox(
      height: 60,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Sw.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: Sw.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: T.label.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (value != null)
            Text(value!, style: T.small.fig.tint(warn ? Sw.star : Sw.text2)),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: Sw.text3),
          const SizedBox(width: 12),
        ],
      ),
    ),
  );
}

class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Documents'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Keep these valid to stay online. We remind you 30 days before one runs out',
                          style: T.body,
                        ),
                        const SizedBox(height: 16),
                        for (final d in s.docs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SwCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(d.name, style: T.label),
                                        const SizedBox(height: 2),
                                        Text(
                                          d.expires == null
                                              ? 'Does not expire'
                                              : d.status == DocStatus.expiring
                                              ? 'Expires in ${d.expires!.difference(DateTime.now()).inDays} days'
                                              : 'Valid until ${dayMonth(d.expires!)} ${d.expires!.year}',
                                          style: T.meta.fig,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (d.status == DocStatus.verified)
                                    const StatusPill(
                                      'Verified',
                                      tone: PillTone.done,
                                    )
                                  else
                                    SwButton(
                                      'Renew',
                                      compact: true,
                                      expand: false,
                                      onPressed: () async {
                                        final ok = await confirmAction(
                                          context,
                                          title:
                                              'Renew ${d.name.toLowerCase()}?',
                                          body:
                                              'Take a clear photo of the new document. We check it within a day.',
                                          confirmLabel: 'Take photo',
                                          cancelLabel: 'Not now',
                                        );
                                        if (ok && context.mounted) {
                                          context.act.renewDoc(d);
                                        }
                                      },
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

class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = s.notices;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              'Notifications',
              trailing: s.unread > 0
                  ? TextButton(
                      onPressed: context.act.markAllRead,
                      child: Text('Mark all read', style: T.small),
                    )
                  : null,
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(
                      child: EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Nothing new',
                        body:
                            'Order updates, payouts and document reminders show up here',
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 32),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Hairline(),
                      itemBuilder: (_, i) {
                        final n = list[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Sw.surface1,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Sw.line),
                                ),
                                child: Icon(n.icon, size: 20, color: Sw.text2),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      n.title,
                                      style: n.read ? T.label.regular : T.label,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(n.body, style: T.small),
                                    const SizedBox(height: 4),
                                    Text(ago(n.at), style: T.meta),
                                  ],
                                ),
                              ),
                              if (!n.read)
                                Container(
                                  margin: const EdgeInsets.only(
                                    top: 6,
                                    left: 8,
                                  ),
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Sw.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget section(String t, String b) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: T.heading),
          const SizedBox(height: 8),
          Text(b, style: T.body),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Safety and cash rules'),
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Draft placeholder. Final rules come from DumaBuy operations.',
                          style: T.meta,
                        ),
                        const SizedBox(height: 20),
                        section(
                          'Cash',
                          'Cash you collect belongs to DumaBuy until you deposit it. Over ${mk(Rules.cashLimit)} you get no cash orders until you deposit.',
                        ),
                        section(
                          'Handover',
                          'Only hand food to someone who shows the QR code or tells you the 4-digit code. If nobody comes out, wait ${Rules.waitMinutes} minutes and contact support.',
                        ),
                        section(
                          'On the road',
                          'Wear your helmet and reflective vest. Never use the phone while riding: the app reads the next step on screen when you stop.',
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

/// Light, dark, or match the phone.
Future<void> _appearance(BuildContext context) async {
  final s = context.act;
  await showSwSheet(
    context,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Appearance', style: T.heading),
          const SizedBox(height: 8),
          for (final (mode, label, sub) in const [
            (ThemeMode.system, 'Match my phone', 'Follows your phone setting'),
            (ThemeMode.light, 'Light', null),
            (ThemeMode.dark, 'Dark', null),
          ])
            OptionRow(
              title: label,
              subtitle: sub,
              selected: s.themeMode == mode,
              onTap: () {
                Navigator.pop(c);
                s.setThemeMode(mode);
              },
            ),
        ],
      ),
    ),
  );
}

String _themeLabel(ThemeMode m) => switch (m) {
  ThemeMode.system => 'Match phone',
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
};
