import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../data/api.dart';
import '../data/locate.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/ui.dart';
import 'location_picker.dart';

/// Quick switcher used from home and checkout.
Future<void> showAddressPicker(BuildContext context) {
  return showSwSheet(
    context,
    builder: (c) {
      final s = c.store;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Deliver to', style: T.heading),
            const SizedBox(height: 12),
            _Shortcut(
              icon: Icons.my_location_rounded,
              label: 'Use my current location',
              onTap: () async {
                Navigator.pop(c);
                toast(context, 'Finding you…');
                final here = await addressHere();
                if (!context.mounted) return;
                if (here == null) {
                  toast(
                    context,
                    'Couldn\'t find you. Turn on location, or search instead',
                  );
                  return;
                }
                await context.act.saveAddress(here);
                if (!context.mounted) return;
                toast(context, 'Delivering to ${here.full}');
              },
            ),
            const SizedBox(height: 8),
            _Shortcut(
              icon: Icons.search_rounded,
              label: 'Search or pick on the map',
              onTap: () async {
                Navigator.pop(c);
                await showAddressSheet(context);
              },
            ),
            const SizedBox(height: 12),
            for (final a in s.addresses)
              OptionRow(
                leading: a.label == 'Work'
                    ? Icons.work_outline_rounded
                    : Icons.home_outlined,
                title: a.label,
                subtitle: a.full,
                selected: s.selectedAddressId == a.id,
                onTap: () {
                  c.act.selectAddress(a.id);
                  Navigator.pop(c);
                },
              ),
            const SizedBox(height: 12),
            SwButton(
              'Add a new address',
              kind: BtnKind.secondary,
              icon: Icons.add_rounded,
              onPressed: () async {
                Navigator.pop(c);
                await showAddressSheet(context);
              },
            ),
          ],
        ),
      );
    },
  );
}

/// Add or edit an address: pick the spot on the map, then fill in the details.
/// Returns the saved address, or null.
Future<Address?> showAddressSheet(
  BuildContext context, {
  Address? editing,
}) async {
  final spot = await pickLocation(context, initial: editing?.at);
  if (spot == null || !context.mounted) return null;
  return showSwSheet<Address>(
    context,
    builder: (_) => _AddressSheet(editing, spot),
  );
}

class _AddressSheet extends StatefulWidget {
  const _AddressSheet(this.editing, this.spot);
  final Address? editing;
  final PickedSpot spot;
  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  late String _label = widget.editing?.label ?? 'Home';
  late String _area = widget.editing?.area ?? widget.spot.place.area;
  late String _city = widget.editing?.city ?? widget.spot.place.city;
  late final _landmark = TextEditingController(
    text: widget.editing?.landmark ?? '',
  );
  bool _saving = false;
  String? _error;
  late final _line = TextEditingController(
    text: widget.editing?.line ?? widget.spot.place.line,
  );
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  late LatLng _at = widget.spot.at;

  /// The place as it will be shown: the map's name for the spot, and area.
  String get _name {
    final line = _line.text.trim();
    return line.isEmpty ? _area : '$line, $_area';
  }

  @override
  void initState() {
    super.initState();
    // A saved address whose pin has moved takes its words from the new spot.
    final before = widget.editing?.at;
    if (widget.editing != null && before != widget.spot.at) _fill(widget.spot);
  }

  void _fill(PickedSpot spot) {
    _at = spot.at;
    _area = spot.place.area;
    _city = spot.place.city;
    _line.text = spot.place.line;
  }

  Future<void> _movePin() async {
    final spot = await pickLocation(context, initial: _at);
    if (spot == null || !mounted || spot.at == _at) return;
    setState(() => _fill(spot));
  }

  @override
  void dispose() {
    _line.dispose();
    _landmark.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = Address(
      id: widget.editing?.id ?? 'a${DateTime.now().millisecondsSinceEpoch}',
      label: _label,
      line: _line.text.trim(),
      area: _area,
      city: _city,
      landmark: _landmark.text.trim(),
      note: _note.text.trim(),
      isDefault: widget.editing?.isDefault ?? false,
      at: _at,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await context.act.saveAddress(a);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = apiErrorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
      children: [
        Text(
          widget.editing == null ? 'New address' : 'Edit address',
          style: T.heading,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final l in const ['Home', 'Work', 'Other'])
              SwChip(
                l,
                selected: _label == l,
                onTap: () => setState(() => _label = l),
              ),
          ],
        ),
        const SizedBox(height: 16),
        // Where the address is: filled in from the pin, and tapped to pick
        // the spot on the map instead.
        Semantics(
          button: true,
          label: 'Location, $_name. Change on the map',
          excludeSemantics: true,
          child: SwCard(
            color: Sw.surface2,
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            onTap: _movePin,
            child: Row(
              children: [
                Icon(Icons.map_outlined, size: 20, color: Sw.accentInk),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Location', style: T.meta),
                      const SizedBox(height: 2),
                      Text(
                        _name,
                        style: T.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Text(
                  'Change',
                  style: T.small.copyWith(
                    color: Sw.accentInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SwField(
          controller: _landmark,
          hint: 'Landmark nearby (optional)',
          icon: Icons.assistant_photo_outlined,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
        ),
        const SizedBox(height: 12),
        // Only the rider sees this: plot, gate, floor.
        SwField(
          controller: _note,
          hint: 'Plot, gate or directions for the rider (optional)',
          icon: Icons.notes_rounded,
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: T.small.tint(Sw.danger)),
        ],
        const SizedBox(height: 20),
        SwButton('Save address', loading: _saving, onPressed: _save),
      ],
    );
  }
}

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});
  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  @override
  void initState() {
    super.initState();
    // One may have been saved on another device.
    context.act.loadAddresses();
  }

  Future<void> _change(Future<void> Function() change, String done) async {
    try {
      await change();
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, apiErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: Stack(
        children: [
          BarPage(
            bar: const TopBar('Saved addresses'),
            builder: (_, top) => ListView(
              padding: EdgeInsets.only(top: top, bottom: 140),
              children: [
                if (s.addresses.isEmpty)
                  const EmptyState(
                    icon: Icons.location_on_outlined,
                    title: 'No saved addresses',
                    body: 'Save home and work so checkout takes one tap',
                  )
                else
                  for (final a in s.addresses)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Sw.pad, 0, Sw.pad, 10),
                      child: SwCard(
                        onTap: () => context.act.selectAddress(a.id),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: SelectMark(
                                selected: s.selectedAddressId == a.id,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.label, style: T.label),
                                  const SizedBox(height: 2),
                                  Text(a.full, style: T.small),
                                  if (a.landmark.isNotEmpty)
                                    Text('Near ${a.landmark}', style: T.meta),
                                  if (a.note.isNotEmpty)
                                    Text(a.note, style: T.meta),
                                  if (a.isDefault) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Default',
                                      style: T.meta.tint(Sw.success),
                                    ),
                                  ] else if (s.signedIn && a.apiId != null)
                                    Semantics(
                                      button: true,
                                      child: InkWell(
                                        onTap: () => _change(
                                          () => s.setDefaultAddress(a.id),
                                          '${a.label} is your default address',
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          child: Text(
                                            'Make default',
                                            style: T.meta.tint(Sw.accentInk),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit',
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 20,
                                color: Sw.text2,
                              ),
                              onPressed: () =>
                                  showAddressSheet(context, editing: a),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: Sw.text2,
                              ),
                              onPressed: () async {
                                final ok = await confirmAction(
                                  context,
                                  title: 'Delete ${a.label}?',
                                  body: a.full,
                                  confirmLabel: 'Delete',
                                  danger: true,
                                );
                                if (ok && mounted) {
                                  await _change(
                                    () => s.deleteAddress(a.id),
                                    '${a.label} deleted',
                                  );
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
          BottomCta(
            child: SwButton(
              'Add a new address',
              icon: Icons.add_rounded,
              onPressed: () => showAddressSheet(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// A one-tap way to set the address: a row with an icon and a chevron.
class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SwCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Sw.accent),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: T.label)),
          Icon(Icons.chevron_right_rounded, color: Sw.text3),
        ],
      ),
    );
  }
}
