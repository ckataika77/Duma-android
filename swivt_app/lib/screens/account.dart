import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/ui.dart';
import 'addresses.dart';
import 'avatar_crop.dart';
import 'chat.dart';
import 'entry.dart';
import 'inbox.dart';
import 'payments.dart';
import 'shell.dart';
import 'wallet.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;

    if (!s.signedIn) {
      return ListView(
        padding: EdgeInsets.fromLTRB(
          Sw.pad,
          MediaQuery.paddingOf(context).top + 24,
          Sw.pad,
          shellBottomInset(context),
        ),
        children: [
          Text('Account', style: T.display),
          EmptyState(
            icon: Icons.person_outline_rounded,
            title: 'You\'re browsing as a guest',
            body: 'Sign in to order, save addresses and keep your points',
            action: SwButton(
              'Sign in',
              compact: true,
              expand: false,
              onPressed: () =>
                  go(context, const LoginScreen(returnResult: true)),
            ),
          ),
          _Group([
            if (kTranslations)
              _Row(
                Icons.translate_rounded,
                'Language',
                value: s.language,
                onTap: () => _language(context),
              ),
            _Row(
              Icons.help_outline_rounded,
              'Help',
              onTap: () => go(context, const SupportScreen()),
            ),
            _Row(
              Icons.description_outlined,
              'Terms and privacy',
              onTap: () => go(context, const LegalScreen()),
            ),
          ]),
        ],
      );
    }

    return FrostPage(
      bottom: shellBottomInset(context),
      header: Row(
        children: [
          const SizedBox(width: 44),
          Expanded(
            child: Center(
              child: Text(
                'Account',
                style: T.heading.copyWith(letterSpacing: -0.35),
              ),
            ),
          ),
          RoundIcon(
            Icons.edit_outlined,
            tooltip: 'Edit profile',
            onTap: () => go(context, const EditProfileScreen()),
          ),
        ],
      ),
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Sw.accent, width: 2),
            ),
            child: Initials(s.name, size: 88, photo: s.photoPath),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            s.name,
            style: T.title.copyWith(fontSize: 24),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_on_outlined, size: 13, color: Sw.text3),
            const SizedBox(width: 5),
            Text(
              '${s.address?.area ?? 'Lilongwe'} · ${s.phone}',
              style: T.small.fig.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
        ),
        const SizedBox(height: 24),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ShineCard(
                  onTap: () => go(context, const WalletScreen()),
                  child: _Stat('Wallet', mk(s.wallet)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ShineCard(
                  onTap: () => go(context, const LoyaltyScreen()),
                  child: _Stat('Points', '${s.points}'),
                ),
              ),
            ],
          ),
        ),
        const GroupLabel('Activity'),
        _Group([
          _Row(
            Icons.location_on_outlined,
            'Saved addresses',
            value: '${s.addresses.length}',
            onTap: () => go(context, const AddressesScreen()),
          ),
          _Row(
            Icons.credit_card_rounded,
            'Payment methods',
            value: s.preferredPay?.title,
            onTap: () => go(context, const PaymentsScreen()),
          ),
          _Row(
            Icons.favorite_border_rounded,
            'Favourites',
            value: '${s.favourites.length}',
            onTap: () => go(context, const FavouritesScreen()),
          ),
          _Row(
            Icons.card_giftcard_rounded,
            'Invite friends',
            value: 'MK 2,000 each',
            onTap: () => go(context, const ReferScreen()),
          ),
        ]),
        const GroupLabel('Settings'),
        _Group([
          _Row(
            Icons.notifications_none_rounded,
            'Notifications',
            value: s.unread > 0 ? '${s.unread} new' : null,
            onTap: () => go(context, const NotificationsScreen()),
          ),
          _Row(
            Icons.tune_rounded,
            'Notification settings',
            onTap: () => go(context, const NotificationSettingsScreen()),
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
        const GroupLabel('App'),
        _Group([
          _Row(
            Icons.chat_bubble_outline_rounded,
            'Get help',
            onTap: () => go(context, const SupportScreen()),
          ),
          _Row(
            Icons.description_outlined,
            'Terms and privacy',
            onTap: () => go(context, const LegalScreen()),
          ),
        ]),
        const SizedBox(height: 32),
        SwButton(
          'Sign out',
          icon: Icons.logout_rounded,
          kind: BtnKind.danger,
          onPressed: () async {
            final ok = await confirmAction(
              context,
              title: 'Sign out?',
              body: 'Your cart will be cleared.',
              confirmLabel: 'Sign out',
              danger: true,
            );
            if (!ok || !context.mounted) return;
            context.act.signOut();
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
          },
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'DumaBuy 1.0.0 · UI preview with demo data',
            style: T.meta,
          ),
        ),
      ],
    );
  }

  Future<void> _language(BuildContext context) async {
    final s = context.act;
    await showSwSheet(
      context,
      builder: (c) {
        return Padding(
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
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label.toUpperCase(), style: T.caps.copyWith(fontSize: 11)),
      const SizedBox(height: 6),
      Text(value, style: T.title.fig),
    ],
  );
}

/// A card of rows, as in evens: radius 20, hairlines indented past the icon.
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
  const _Row(this.icon, this.label, {this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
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
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (value != null) Text(value!, style: T.small.fig),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, size: 18, color: Sw.text3),
        ],
      ),
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: context.act.name);
  late final _email = TextEditingController(text: context.act.email);
  late DateTime? _birthday = context.act.birthday;
  String? _nameError;
  String? _emailError;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  bool _picking = false;

  /// Gallery, then the square cropper (as in evens), then saved at once:
  /// the photo doesn't wait for "Save".
  Future<void> _pickPhoto() async {
    if (_picking) return;
    _picking = true;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        // Bounded so the cropper gets predictable input.
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      // A full-screen dialog, so iOS' edge swipe can't pop it mid-crop.
      final file = await Navigator.of(context).push<File?>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => AvatarCropScreen(sourceFile: File(picked.path)),
        ),
      );
      if (file == null || !mounted) return;
      context.act.setPhoto(file.path);
      toast(context, 'Profile photo updated');
    } catch (_) {
      if (mounted) toast(context, 'Couldn\'t open your photos');
    } finally {
      _picking = false;
    }
  }

  void _save() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    setState(() {
      _nameError = name.split(' ').length < 2
          ? 'Add your first and last name'
          : null;
      _emailError =
          email.isNotEmpty &&
              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
          ? 'That email doesn\'t look right'
          : null;
    });
    if (_nameError != null || _emailError != null) return;
    context.act.updateProfile(name: name, email: email, birthday: _birthday);
    toast(context, 'Profile saved');
    Navigator.pop(context);
  }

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
                const TopBar('Edit profile'),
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
                            Center(
                              child: Semantics(
                                button: true,
                                label: s.photoPath == null
                                    ? 'Add a profile photo'
                                    : 'Change profile photo',
                                child: PressScale(
                                  child: GestureDetector(
                                    onTap: _pickPhoto,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Initials(
                                          _name.text.isEmpty
                                              ? s.name
                                              : _name.text,
                                          size: 96,
                                          photo: s.photoPath,
                                        ),
                                        // A camera badge says the photo
                                        // can be changed.
                                        Positioned(
                                          right: -2,
                                          bottom: -2,
                                          child: Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: Sw.accent,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Sw.bg,
                                                width: 3,
                                              ),
                                            ),
                                            child: Icon(
                                              Icons.photo_camera_rounded,
                                              size: 15,
                                              color: Sw.onAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    onPressed: _pickPhoto,
                                    style: TextButton.styleFrom(
                                      foregroundColor: Sw.accentInk,
                                    ),
                                    child: Text(
                                      s.photoPath == null
                                          ? 'Add a photo'
                                          : 'Change photo',
                                    ),
                                  ),
                                  if (s.photoPath != null)
                                    TextButton(
                                      onPressed: () {
                                        context.act.setPhoto(null);
                                        toast(context, 'Photo removed');
                                      },
                                      style: TextButton.styleFrom(
                                        foregroundColor: Sw.text2,
                                      ),
                                      child: const Text('Remove'),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text('Full name', style: T.small),
                            const SizedBox(height: 8),
                            SwField(
                              controller: _name,
                              errorText: _nameError,
                              textCapitalization: TextCapitalization.words,
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 16),
                            Text('Mobile number', style: T.small),
                            const SizedBox(height: 8),
                            SwField(
                              readOnly: true,
                              hint: s.phone,
                              suffix: Padding(
                                padding: const EdgeInsets.only(right: 16),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 16,
                                      color: Sw.success,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Verified',
                                      style: T.meta.tint(Sw.success),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text('Email for receipts', style: T.small),
                            const SizedBox(height: 8),
                            SwField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              errorText: _emailError,
                            ),
                            const SizedBox(height: 16),
                            Text('Birthday', style: T.small),
                            const SizedBox(height: 8),
                            SwField(
                              readOnly: true,
                              hint: _birthday == null
                                  ? 'Add it for a birthday treat'
                                  : '${_birthday!.day} ${dayMonth(_birthday!).split(' ').last} ${_birthday!.year}',
                              icon: Icons.cake_outlined,
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      _birthday ?? DateTime(1995, 6, 15),
                                  firstDate: DateTime(1930),
                                  lastDate: DateTime.now().subtract(
                                    const Duration(days: 365 * 13),
                                  ),
                                );
                                if (d != null) setState(() => _birthday = d);
                              },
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
          BottomCta(child: SwButton('Save', onPressed: _save)),
        ],
      ),
    );
  }
}

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    Widget row(
      String title,
      String sub,
      bool value,
      ValueChanged<bool>? onChanged,
    ) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.label.regular),
                const SizedBox(height: 2),
                Text(sub, style: T.meta),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Notification settings'),
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                    child: Column(
                      children: [
                        row(
                          'Order updates',
                          'Always on, so you know where your food is',
                          true,
                          null,
                        ),
                        row(
                          'Offers and deals',
                          'Discounts from restaurants near you',
                          s.notifyPrefs['Offers and deals']!,
                          (v) => context.act.setPref('Offers and deals', v),
                        ),
                        row(
                          'SMS updates',
                          'Order updates by SMS when you have no data',
                          s.notifyPrefs['SMS updates']!,
                          (v) => context.act.setPref('SMS updates', v),
                        ),
                        row(
                          'Email receipts',
                          'A receipt for every delivered order',
                          s.notifyPrefs['Email receipts']!,
                          (v) => context.act.setPref('Email receipts', v),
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

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget section(String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: T.heading),
          const SizedBox(height: 8),
          Text(body, style: T.body),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar('Terms and privacy'),
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Draft placeholder. The final terms come from DumaBuy\'s legal team.',
                          style: T.meta,
                        ),
                        const SizedBox(height: 20),
                        section(
                          'Orders and payment',
                          'Prices are set by each restaurant and shown in Malawi Kwacha. Delivery and service fees are shown before you pay.',
                        ),
                        section(
                          'Cancellations and refunds',
                          'You can cancel for free until the restaurant accepts. Refunds for problems with an order go to your DumaBuy wallet.',
                        ),
                        section(
                          'Your data',
                          'We use your phone number to sign you in and your address to deliver. Riders see only what they need to deliver your order.',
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
