import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/map.dart';
import '../widgets/ui.dart';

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
            const SizedBox(height: 8),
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

/// Add or edit an address. Returns the saved address, or null.
Future<Address?> showAddressSheet(BuildContext context, {Address? editing}) {
  return showSwSheet<Address>(context, builder: (_) => _AddressSheet(editing));
}

class _AddressSheet extends StatefulWidget {
  const _AddressSheet(this.editing);
  final Address? editing;
  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  late String _label = widget.editing?.label ?? 'Home';
  late String _area = widget.editing?.area ?? 'Area 47';
  late final _line = TextEditingController(text: widget.editing?.line ?? '');
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  String? _error;

  @override
  void dispose() {
    _line.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (_line.text.trim().length < 4) {
      setState(
        () => _error =
            'Add a plot number, street or building so the rider can find you',
      );
      return;
    }
    final a = Address(
      id: widget.editing?.id ?? 'a${DateTime.now().millisecondsSinceEpoch}',
      label: _label,
      line: _line.text.trim(),
      area: _area,
      note: _note.text.trim(),
    );
    context.act.saveAddress(a);
    Navigator.pop(context, a);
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
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: const MapArt(pinOnly: true, height: 140),
        ),
        const SizedBox(height: 6),
        Text(
          'The pin is placed from your area. Adjusting it arrives with real maps.',
          style: T.meta,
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
        DropdownButtonFormField<String>(
          initialValue: _area,
          dropdownColor: Sw.surface2,
          style: T.label.regular,
          iconEnabledColor: Sw.text3,
          decoration: InputDecoration(
            filled: true,
            fillColor: Sw.surface2,
            labelText: 'Area',
            labelStyle: T.small,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Sw.rControl),
              borderSide: BorderSide(color: Sw.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Sw.rControl),
              borderSide: BorderSide(color: Sw.line),
            ),
          ),
          items: [
            for (final a in lilongweAreas)
              DropdownMenuItem(value: a, child: Text('$a, Lilongwe')),
          ],
          onChanged: (v) => setState(() => _area = v ?? _area),
        ),
        const SizedBox(height: 12),
        SwField(
          controller: _line,
          hint: 'Plot, street or building',
          icon: Icons.location_on_outlined,
          errorText: _error,
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        SwField(
          controller: _note,
          hint: 'Directions for the rider (optional)',
          icon: Icons.notes_rounded,
        ),
        const SizedBox(height: 20),
        SwButton('Save address', onPressed: _save),
      ],
    );
  }
}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});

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
                const TopBar('Saved addresses'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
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
                            padding: const EdgeInsets.fromLTRB(
                              Sw.pad,
                              0,
                              Sw.pad,
                              10,
                            ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(a.label, style: T.label),
                                        const SizedBox(height: 2),
                                        Text(a.full, style: T.small),
                                        if (a.note.isNotEmpty)
                                          Text(a.note, style: T.meta),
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
                                      if (ok && context.mounted) {
                                        context.act.deleteAddress(a.id);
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
