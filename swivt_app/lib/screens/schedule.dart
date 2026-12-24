import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../data/api.dart';
import '../data/catalog.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../data/trip.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';

/// The most days ahead the API takes an order.
const _ahead = 7;

/// Asks when an order from [r] is for, and keeps the answer.
Future<void> pickTime(BuildContext context, Restaurant r) async {
  final s = context.act;
  final picked = await showSwSheet<(DateTime?,)>(
    context,
    builder: (_) => _TimeSheet(
      r,
      mode: s.modeFor(r),
      current: s.whenFor(r),
      to: s.address?.at ?? homePin,
    ),
  );
  if (picked == null || !context.mounted) return;
  final problem = await s.setWhen(r, picked.$1);
  if (problem != null && context.mounted) toast(context, problem);
}

/// The days and times a branch can have an order ready.
class _TimeSheet extends StatefulWidget {
  const _TimeSheet(
    this.r, {
    required this.mode,
    required this.current,
    required this.to,
  });
  final Restaurant r;
  final Fulfilment mode;
  final DateTime? current;
  final LatLng to;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  static DateTime _date(DateTime t) => DateTime(t.year, t.month, t.day);

  final _today = _date(inMalawi(DateTime.now()));
  late DateTime _day = widget.current == null
      ? _today
      : _date(inMalawi(widget.current!));
  late Future<List<DateTime>> _slots = _read();

  Future<List<DateTime>> _read() =>
      fetchSlots(widget.r, widget.mode, _day, widget.to);

  void _pickDay(DateTime day) => setState(() {
    _day = day;
    _slots = _read();
  });

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('When do you want it?', style: T.heading),
                const SizedBox(height: 8),
                OptionRow(
                  title: 'As soon as possible',
                  subtitle: r.open ? r.eta : 'Closed until ${r.opens}',
                  selected: widget.current == null,
                  enabled: r.open || widget.current != null,
                  onTap: () => Navigator.pop(context, (null,)),
                ),
                const SizedBox(height: 8),
                Text('Or pick a time', style: T.label),
                const SizedBox(height: 10),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
            child: Row(
              spacing: 8,
              children: [
                for (var i = 0; i <= _ahead; i++)
                  if (DateTime(_today.year, _today.month, _today.day + i)
                      case final day)
                    SwChip(
                      dayLabel(day, _today),
                      selected: day == _day,
                      onTap: () => _pickDay(day),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 220,
            child: FutureBuilder(
              future: _slots,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                final times = snap.data ?? const [];
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                  child: snap.hasError
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(apiErrorText(snap.error!), style: T.small),
                            const SizedBox(height: 16),
                            SwButton(
                              'Try again',
                              kind: BtnKind.secondary,
                              onPressed: () => _pickDay(_day),
                            ),
                          ],
                        )
                      : times.isEmpty
                      ? Text(
                          'No times left on this day. Try another.',
                          style: T.small,
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final t in times)
                              SwChip(
                                clock(inMalawi(t)),
                                selected: t == widget.current,
                                onTap: () => Navigator.pop(context, (t,)),
                              ),
                          ],
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
