import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'rate.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.threadId,
    required this.title,
    this.subtitle,
    this.header,
    this.quickReplies = const [],
  });
  final String threadId;
  final String title;
  final String? subtitle;
  final WidgetBuilder? header;
  final List<String> quickReplies;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    context.act.send(widget.threadId, text);
    _ctrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final msgs = s.thread(widget.threadId);
    final typing = s.typing.contains(widget.threadId);
    final count = msgs.length + (typing ? 1 : 0);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(widget.title, subtitle: widget.subtitle),
            if (widget.header != null) widget.header!(context),
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: count,
                itemBuilder: (_, i) {
                  if (typing && i == 0) {
                    return const _Bubble(
                      text: 'Typing…',
                      mine: false,
                      faint: true,
                    );
                  }
                  final m = msgs[msgs.length - 1 - (i - (typing ? 1 : 0))];
                  return _Bubble(text: m.text, mine: m.mine, time: clock(m.at));
                },
              ),
            ),
            if (widget.quickReplies.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: widget.quickReplies.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => SwChip(
                    widget.quickReplies[i],
                    onTap: () => _send(widget.quickReplies[i]),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SwField(
                      controller: _ctrl,
                      hint: 'Message',
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: Sw.accent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _send(_ctrl.text),
                      child: const SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          Icons.arrow_upward_rounded,
                          color: Sw.onAccent,
                          semanticLabel: 'Send',
                        ),
                      ),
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

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.text,
    required this.mine,
    this.time,
    this.faint = false,
  });
  final String text;
  final bool mine;
  final String? time;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: mine ? Sw.surface3 : Sw.surface1,
            border: mine ? null : Border.all(color: Sw.line),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 6),
              bottomRight: Radius.circular(mine ? 6 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(text, style: T.body.tint(faint ? Sw.text3 : Sw.text)),
              if (time != null) ...[
                const SizedBox(height: 2),
                Text(time!, style: T.meta.fig),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class TicketScreen extends StatelessWidget {
  const TicketScreen({super.key, required this.ticketId});
  final String ticketId;

  @override
  Widget build(BuildContext context) {
    final t = context.store.tickets.firstWhere((x) => x.id == ticketId);
    return ChatScreen(
      threadId: 'ticket:${t.id}',
      title: 'Ticket ${t.id}',
      subtitle: '${t.topic} · ${t.orderId}',
      header: (c) {
        final tk = c.store.tickets.firstWhere((x) => x.id == ticketId);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: SwCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                StatusPill(
                  tk.status.label,
                  tone: tk.status == TicketStatus.resolved
                      ? PillTone.done
                      : PillTone.neutral,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tk.outcome ?? 'We usually reply within 15 minutes',
                    style: T.small,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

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
                const TopBar('Help'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            Text('Your tickets', style: T.heading),
                            const SizedBox(height: 10),
                            if (s.tickets.isEmpty)
                              Text('No open tickets', style: T.small)
                            else
                              for (final t in s.tickets)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: SwCard(
                                    onTap: () => go(
                                      context,
                                      TicketScreen(ticketId: t.id),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${t.topic} · ${t.orderId}',
                                                style: T.label,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Ticket ${t.id} · ${ago(t.at)}',
                                                style: T.meta.fig,
                                              ),
                                            ],
                                          ),
                                        ),
                                        StatusPill(
                                          t.status.label,
                                          tone:
                                              t.status == TicketStatus.resolved
                                              ? PillTone.done
                                              : PillTone.neutral,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            const SizedBox(height: 24),
                            Text('Report a problem', style: T.heading),
                            const SizedBox(height: 4),
                            Text(
                              'Pick the order it happened on',
                              style: T.small,
                            ),
                            const SizedBox(height: 10),
                            if (s.orders.isEmpty)
                              Text('You haven\'t ordered yet', style: T.small)
                            else
                              SwCard(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    for (final (i, o)
                                        in s.orders.take(4).indexed) ...[
                                      if (i > 0) const Hairline(),
                                      InkWell(
                                        onTap: () => go(
                                          context,
                                          ReportScreen(orderId: o.id),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      o.restaurant.name,
                                                      style: T.label,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${o.id} · ${ago(o.placedAt)}',
                                                      style: T.meta.fig,
                                                    ),
                                                  ],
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
                                  ],
                                ),
                              ),
                            const SizedBox(height: 24),
                            Text('Common questions', style: T.heading),
                            const SizedBox(height: 4),
                            Theme(
                              data: Theme.of(
                                context,
                              ).copyWith(dividerColor: Colors.transparent),
                              child: Column(
                                children: [
                                  for (final f in faqs)
                                    ExpansionTile(
                                      tilePadding: EdgeInsets.zero,
                                      childrenPadding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      iconColor: Sw.text2,
                                      collapsedIconColor: Sw.text3,
                                      title: Text(f.q, style: T.label.regular),
                                      children: [
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(f.a, style: T.small),
                                        ),
                                      ],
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
              ],
            ),
          ),
          BottomCta(
            child: SwButton(
              'Chat with support',
              icon: Icons.support_agent_outlined,
              onPressed: () => go(
                context,
                const ChatScreen(
                  threadId: 'support',
                  title: 'DumaBuy support',
                  subtitle: 'Usually replies in 5 minutes',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
