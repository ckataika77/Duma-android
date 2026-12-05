import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/ui.dart';
import 'chat.dart';

class RateScreen extends StatefulWidget {
  const RateScreen({super.key, required this.orderId, this.initial = 0});
  final String orderId;
  final int initial;
  @override
  State<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends State<RateScreen> {
  late int _food = widget.initial;
  int _rider = 0;
  final _foodTags = <String>{};
  final _riderTags = <String>{};
  final _text = TextEditingController();
  int _photos = 0;

  static const _good = [
    'Tasty',
    'Hot on arrival',
    'Good portion',
    'Well packed',
  ];
  static const _bad = ['Cold', 'Small portion', 'Missing items', 'Spilled'];
  static const _riderGood = ['Friendly', 'On time', 'Careful with food'];
  static const _riderBad = ['Late', 'Rude', 'Couldn\'t find me'];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Widget _stars(int value, ValueChanged<int> onTap) => Row(
    children: [
      for (var i = 1; i <= 5; i++)
        IconButton(
          tooltip: '$i stars',
          onPressed: () => onTap(i),
          icon: Icon(
            i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 36,
            color: i <= value ? Sw.star : Sw.text4,
          ),
        ),
    ],
  );

  Widget _tags(List<String> all, Set<String> picked) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final t in all)
        SwChip(
          t,
          selected: picked.contains(t),
          onTap: () => setState(
            () => picked.contains(t) ? picked.remove(t) : picked.add(t),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final o = context.store.orderById(widget.orderId);
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar(
                  'Rate your order',
                  subtitle: '${o.id} · ${dayLabel(o.placedAt)}',
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 12),
                            Text(
                              'How was the food from ${o.restaurant.name}?',
                              style: T.heading,
                            ),
                            const SizedBox(height: 8),
                            _stars(
                              _food,
                              (v) => setState(() {
                                _food = v;
                                _foodTags.clear();
                              }),
                            ),
                            if (_food > 0) ...[
                              const SizedBox(height: 8),
                              _tags(_food >= 4 ? _good : _bad, _foodTags),
                            ],
                            if (o.rider != null) ...[
                              const SizedBox(height: 28),
                              Text(
                                'And ${o.rider!.first}, your rider?',
                                style: T.heading,
                              ),
                              const SizedBox(height: 8),
                              _stars(
                                _rider,
                                (v) => setState(() {
                                  _rider = v;
                                  _riderTags.clear();
                                }),
                              ),
                              if (_rider > 0) ...[
                                const SizedBox(height: 8),
                                _tags(
                                  _rider >= 4 ? _riderGood : _riderBad,
                                  _riderTags,
                                ),
                              ],
                            ],
                            const SizedBox(height: 28),
                            Text('Anything to add?', style: T.heading),
                            const SizedBox(height: 10),
                            SwField(
                              controller: _text,
                              hint: 'Your review is shown with your first name',
                              maxLines: 4,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                for (var i = 0; i < _photos; i++) ...[
                                  PlateArt(
                                    kind: o.lines.first.item.kind,
                                    seed: o.lines.first.item.seed + i,
                                    width: 64,
                                    height: 64,
                                    radius: 12,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (_photos < 3)
                                  InkWell(
                                    onTap: () => setState(() => _photos++),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: Sw.surface1,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Sw.line),
                                      ),
                                      child: Icon(
                                        Icons.add_a_photo_outlined,
                                        color: Sw.text2,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Add up to 3 photos of your food',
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
          BottomCta(
            child: SwButton(
              'Send review',
              onPressed: _food == 0
                  ? null
                  : () {
                      context.act.rate(
                        o,
                        food: _food,
                        rider: _rider == 0 ? null : _rider,
                        tags: [..._foodTags, ..._riderTags],
                        text: _text.text,
                      );
                      toast(context, 'Thanks. You earned 20 points');
                      Navigator.pop(context);
                    },
            ),
          ),
        ],
      ),
    );
  }
}

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _topics = [
    'Missing item',
    'Wrong item',
    'Food quality or safety',
    'Late delivery',
    'Rider behaviour',
    'Charged incorrectly',
  ];
  static const _itemTopics = {
    'Missing item',
    'Wrong item',
    'Food quality or safety',
  };
  static const _resolutions = ['Refund to my wallet', 'Just letting you know'];

  String? _topic;
  final _items = <CartLine>{};
  final _details = TextEditingController();
  String _resolution = _resolutions.first;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  void _submit(Order o) {
    if (_topic == null) {
      setState(() => _error = 'Choose what went wrong');
      return;
    }
    if (_itemTopics.contains(_topic) && _items.isEmpty) {
      setState(() => _error = 'Choose the dishes this is about');
      return;
    }
    if (_details.text.trim().length < 10) {
      setState(
        () =>
            _error = 'Tell us a little more, so we can sort it out first time',
      );
      return;
    }
    final t = context.act.report(
      o,
      topic: _topic!,
      items: _items.toList(),
      details: _details.text.trim(),
      resolution: _resolution,
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => TicketScreen(ticketId: t.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = context.store.orderById(widget.orderId);
    final needsItems = _itemTopics.contains(_topic);
    final refundAmount = _items.fold(0, (a, l) => a + l.total);
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar(
                  'Report a problem',
                  subtitle: '${o.id} · ${o.restaurant.name}',
                ),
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
                            Text('What went wrong?', style: T.heading),
                            for (final t in _topics)
                              OptionRow(
                                title: t,
                                selected: _topic == t,
                                onTap: () => setState(() {
                                  _topic = t;
                                  _error = null;
                                }),
                              ),
                            if (_topic == 'Food quality or safety') ...[
                              const SizedBox(height: 8),
                              SwCard(
                                color: Sw.surface2,
                                child: Text(
                                  'Safety reports go straight to our trust team. If someone is unwell, get medical help first.',
                                  style: T.small.tint(Sw.text),
                                ),
                              ),
                            ],
                            if (needsItems) ...[
                              const SizedBox(height: 24),
                              Text('Which dishes?', style: T.heading),
                              for (final l in o.lines)
                                OptionRow(
                                  title: '${l.qty}× ${l.item.name}',
                                  trailing: mk(l.total),
                                  square: true,
                                  selected: _items.contains(l),
                                  onTap: () => setState(
                                    () => _items.contains(l)
                                        ? _items.remove(l)
                                        : _items.add(l),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 24),
                            Text('Details', style: T.heading),
                            const SizedBox(height: 10),
                            SwField(
                              controller: _details,
                              hint: 'What happened?',
                              maxLines: 4,
                              onChanged: (_) => setState(() => _error = null),
                            ),
                            const SizedBox(height: 24),
                            Text('What would help?', style: T.heading),
                            for (final r in _resolutions)
                              OptionRow(
                                title: r,
                                subtitle:
                                    r == _resolutions.first && refundAmount > 0
                                    ? 'Up to ${mk(refundAmount)}, usually within 15 minutes'
                                    : null,
                                selected: _resolution == r,
                                onTap: () => setState(() => _resolution = r),
                              ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(_error!, style: T.small.tint(Sw.danger)),
                            ],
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
            child: SwButton('Send report', onPressed: () => _submit(o)),
          ),
        ],
      ),
    );
  }
}
