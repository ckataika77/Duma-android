import 'package:flutter/material.dart';

import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';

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
    final typing = s.typing(widget.threadId);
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
