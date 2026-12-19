import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/catalog.dart' show Json;
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/account_fields.dart';
import '../widgets/ui.dart';

/// One of the two ways the API can reach an account.
enum Contact {
  phone('mobile number'),
  email('email');

  const Contact(this.label);

  /// As it reads inside a sentence.
  final String label;

  String path(String rest) => 'me/$name/$rest';
}

/// A page with one form on it: [send] runs the request, and the failure shows
/// under the fields.
mixin _Form<W extends StatefulWidget> on State<W> {
  bool busy = false;
  String? failure;

  void changed([String? _]) => setState(() => failure = null);

  /// Runs [request], then [then] if it worked and the page is still open.
  Future<void> send(
    Future<void> Function() request, {
    required VoidCallback then,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
    });
    Object? error;
    try {
      await request();
    } catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      failure = error == null ? null : apiErrorText(error);
    });
    error == null ? then() : failed(error);
  }

  /// For a page that does more about a failure than show it.
  void failed(Object error) {}

  Widget page({
    required String title,
    required String intro,
    required List<Widget> fields,
    required String action,
    required VoidCallback? onAction,
    List<Widget> below = const [],
  }) => Scaffold(
    body: BarPage(
      bar: TopBar(title),
      builder: (_, top) => ListView(
        padding: EdgeInsets.fromLTRB(Sw.pad, top + 12, Sw.pad, 32),
        children: [
          Text(intro, style: T.small.copyWith(fontSize: 14, height: 1.5)),
          const SizedBox(height: 20),
          for (final f in fields) ...[f, const SizedBox(height: 12)],
          if (failure != null) ...[
            Text(failure!, style: T.small.tint(Sw.danger)),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 4),
          SwButton(action, loading: busy, onPressed: onAction),
          ...below,
        ],
      ),
    ),
  );
}

/// Sign-in details: number, email, password, and where the account is in use.
class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  Future<void> _verify(BuildContext context, Contact c, String value) async {
    try {
      await context.act.account('POST', c.path('verification'));
    } catch (e) {
      if (context.mounted) toast(context, apiErrorText(e));
      return;
    }
    if (!context.mounted) return;
    final done = await go<bool>(
      context,
      CodeScreen(
        sentTo: value,
        path: c.path('verify'),
        resend: c.path('verification'),
      ),
    );
    if (done == true && context.mounted) {
      toast(context, c == Contact.phone ? 'Number verified' : 'Email verified');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    Widget contact(Contact c, IconData icon, String value, bool verified) =>
        _Detail(
          icon: icon,
          title: value.isEmpty ? 'No ${c.label}' : value,
          note: value.isEmpty
              ? 'Add one as another way in'
              : verified
              ? 'Verified'
              : 'Not verified',
          good: verified,
          actions: [
            if (value.isNotEmpty && !verified)
              ('Verify', () => _verify(context, c, value)),
            (
              value.isEmpty ? 'Add' : 'Change',
              () async {
                if (await go<bool>(context, ContactScreen(c)) == true &&
                    context.mounted) {
                  toast(context, 'Your ${c.label} is saved');
                }
              },
            ),
          ],
        );
    return Scaffold(
      body: BarPage(
        bar: const TopBar('Sign-in and security'),
        builder: (_, top) => ListView(
          padding: EdgeInsets.fromLTRB(Sw.pad, top, Sw.pad, 32),
          children: [
            const GroupLabel('How you sign in'),
            SwCard(
              child: Column(
                children: [
                  contact(
                    Contact.phone,
                    Icons.phone_iphone_rounded,
                    s.phone,
                    s.phoneVerified,
                  ),
                  const Hairline(),
                  contact(
                    Contact.email,
                    Icons.mail_outline_rounded,
                    s.email,
                    s.emailVerified,
                  ),
                  if (s.hasPassword) ...[
                    const Hairline(),
                    _Detail(
                      icon: Icons.lock_outline_rounded,
                      title: 'Password',
                      note: 'Changing it signs out your other devices',
                      actions: [
                        (
                          'Change',
                          () async {
                            if (await go<bool>(
                                      context,
                                      const ChangePasswordScreen(),
                                    ) ==
                                    true &&
                                context.mounted) {
                              toast(context, 'Password changed');
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (!s.phoneVerified && !s.emailVerified) ...[
              const SizedBox(height: 12),
              Text(
                'Verify your number or email. Without one, you can’t get back '
                'in if you forget your password.',
                style: T.small,
              ),
            ],
            const _Devices(),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.icon,
    required this.title,
    required this.note,
    this.good = false,
    this.actions = const [],
  });
  final IconData icon;
  final String title;
  final String note;
  final bool good;
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    // Two buttons beside a phone number would cut it off.
    final under = actions.length > 1;
    final buttons = [
      for (final (label, onTap) in actions)
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: Sw.accentInk,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(44, 44),
          ),
          child: Text(label),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Sw.text2),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: T.label.regular.fig,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(note, style: good ? T.meta.tint(Sw.success) : T.meta),
                if (under)
                  Transform.translate(
                    offset: const Offset(-10, 0),
                    child: Row(children: buttons),
                  ),
              ],
            ),
          ),
          if (!under) ...buttons,
        ],
      ),
    );
  }
}

/// The phones and computers the account is signed in on.
class _Devices extends StatefulWidget {
  const _Devices();

  @override
  State<_Devices> createState() => _DevicesState();
}

class _DevicesState extends State<_Devices> {
  List<Json>? _list;
  String? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final reply = await context.act.account('GET', 'me/tokens');
      if (!mounted) return;
      setState(() {
        _list = (reply['data'] as List).cast<Json>();
        _failure = null;
      });
    } catch (e) {
      if (mounted) setState(() => _failure = apiErrorText(e));
    }
  }

  Future<void> _signOut(String method, String path, String done) async {
    if (_busy) return;
    _busy = true;
    try {
      await context.act.account(method, path);
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, apiErrorText(e));
    } finally {
      _busy = false;
    }
    if (mounted) await _load();
  }

  static String _when(Json d) {
    final used = d['last_used_at'] as String?;
    final at = DateTime.parse(used ?? d['created_at'] as String).toLocal();
    return '${used == null ? 'Signed in' : 'Last used'} ${dayMonth(at)}, '
        '${clock(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('Signed-in devices'),
        if (list == null && _failure == null)
          const SwCard(child: SizedBox(height: 52))
        else if (list == null) ...[
          Text(_failure!, style: T.small),
          const SizedBox(height: 12),
          SwButton('Try again', kind: BtnKind.secondary, onPressed: _load),
        ] else
          SwCard(
            child: Column(
              children: [
                for (final (i, d) in list.indexed) ...[
                  if (i > 0) const Hairline(),
                  _Detail(
                    icon: Icons.devices_rounded,
                    title: d['name'] as String,
                    note: d['is_current'] == true ? 'This device' : _when(d),
                    good: d['is_current'] == true,
                    actions: [
                      if (d['is_current'] != true)
                        (
                          'Sign out',
                          () => _signOut(
                            'DELETE',
                            'me/tokens/${d['id']}',
                            'Device signed out',
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        if (list != null && list.length > 1) ...[
          const SizedBox(height: 12),
          SwButton(
            'Sign out all other devices',
            kind: BtnKind.secondary,
            onPressed: () async {
              if (await confirmAction(
                    context,
                    title: 'Sign out all other devices?',
                    body: 'You stay signed in on this phone.',
                    confirmLabel: 'Sign them out',
                  ) &&
                  mounted) {
                await _signOut(
                  'POST',
                  'me/tokens/revoke-others',
                  'Other devices signed out',
                );
              }
            },
          ),
        ],
      ],
    );
  }
}

/// Takes the code the API sent to [sentTo]. Pops true once it is accepted.
class CodeScreen extends StatefulWidget {
  const CodeScreen({
    super.key,
    required this.sentTo,
    required this.path,
    required this.resend,
    this.resendBody,
    this.canSkip = false,
  });
  final String sentTo;

  /// Where the code goes, and where to ask for another.
  final String path;
  final String resend;
  final Map<String, dynamic>? resendBody;

  /// Offers to do it another time, for someone who has just signed up.
  final bool canSkip;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> with _Form {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _confirm() => send(
    () => context.act.confirmCode(widget.path, _code.text),
    then: () => Navigator.pop(context, true),
  );

  @override
  Widget build(BuildContext context) {
    final ready = _code.text.length == 6;
    return page(
      title: 'Enter your code',
      intro: 'We sent a 6-digit code to ${widget.sentTo}.',
      fields: [
        CodeField(
          controller: _code,
          onChanged: changed,
          onSubmitted: ready ? _confirm : null,
        ),
      ],
      action: 'Confirm',
      onAction: ready ? _confirm : null,
      below: [
        const SizedBox(height: 8),
        SwButton(
          'Send another code',
          kind: BtnKind.quiet,
          onPressed: busy
              ? null
              : () => send(
                  () => context.act.account(
                    'POST',
                    widget.resend,
                    widget.resendBody,
                  ),
                  then: () => toast(context, 'New code sent'),
                ),
        ),
        if (widget.canSkip)
          SwButton(
            'Do this later',
            kind: BtnKind.quiet,
            onPressed: () => Navigator.pop(context),
          ),
      ],
    );
  }
}

/// Adds or changes the number or email. The code goes to the new one, and
/// nothing changes until it is confirmed. Pops true once it is.
///
/// When another account has it but never confirmed it, the customer can claim
/// it the same way.
class ContactScreen extends StatefulWidget {
  const ContactScreen(this.contact, {super.key});
  final Contact contact;

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> with _Form {
  final _value = TextEditingController();
  final _password = TextEditingController();
  bool _taken = false;

  bool get _phone => widget.contact == Contact.phone;
  String get _sent => _phone ? fullPhone(_value.text) : _value.text.trim();
  bool get _ready =>
      _password.text.isNotEmpty &&
      (_phone
          ? phoneOk(_value.text)
          : RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_sent));

  @override
  void dispose() {
    _value.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  void failed(Object error) {
    if (error is ApiException && error.contactTaken) {
      setState(() => _taken = true);
    }
  }

  void _valueChanged(String _) {
    _taken = false;
    changed();
  }

  void _start(String how) {
    final path = widget.contact.path(how);
    final body = {
      widget.contact.name: _sent,
      if (_phone) 'phone_country': 'MW',
      'current_password': _password.text,
    };
    send(
      () => context.act.account('POST', path, body),
      then: () async {
        final done = await go<bool>(
          context,
          CodeScreen(
            sentTo: body[widget.contact.name]!,
            path: '$path/verify',
            resend: path,
            resendBody: body,
          ),
        );
        if (done == true && mounted) Navigator.pop(context, true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final now = _phone ? s.phone : s.email;
    final label = widget.contact.label;
    return page(
      title: now.isEmpty ? 'Add your $label' : 'Change your $label',
      intro: 'We’ll send a code to the new one to check it’s yours.',
      fields: [
        if (_phone)
          PhoneField(
            controller: _value,
            autofocus: true,
            onChanged: _valueChanged,
          )
        else
          SwField(
            controller: _value,
            hint: 'Email',
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onChanged: _valueChanged,
          ),
        PasswordField(
          controller: _password,
          hint: 'Your password',
          onChanged: changed,
          onSubmitted: _ready ? () => _start('change') : null,
        ),
      ],
      action: 'Send code',
      onAction: _ready ? () => _start('change') : null,
      below: [
        if (_taken) ...[
          const SizedBox(height: 20),
          Text(
            'If this $label is yours and the other account never verified it, '
            'you can move it here. The other account loses it.',
            style: T.small,
          ),
          const SizedBox(height: 12),
          SwButton(
            'It’s mine, send a code',
            kind: BtnKind.secondary,
            onPressed: busy || !_ready ? null : () => _start('claim'),
          ),
        ],
      ],
    );
  }
}

/// Pops true once the password is changed.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen>
    with _Form {
  final _now = TextEditingController();
  final _next = TextEditingController();

  @override
  void dispose() {
    _now.dispose();
    _next.dispose();
    super.dispose();
  }

  void _save() => send(
    () => context.act.account('PUT', 'me/password', {
      'current_password': _now.text,
      'password': _next.text,
      'password_confirmation': _next.text,
    }),
    then: () => Navigator.pop(context, true),
  );

  @override
  Widget build(BuildContext context) {
    final ready = _now.text.isNotEmpty && newPasswordOk(_next.text);
    return page(
      title: 'Change password',
      intro: 'This signs out your other devices. You stay signed in here.',
      fields: [
        PasswordField(
          controller: _now,
          hint: 'Current password',
          autofocus: true,
          onChanged: changed,
        ),
        PasswordField(
          controller: _next,
          hint: 'New password',
          fresh: true,
          onChanged: changed,
          onSubmitted: ready ? _save : null,
        ),
      ],
      action: 'Change password',
      onAction: ready ? _save : null,
    );
  }
}

/// Gets someone back in with a code and a new password. Pops true once it is
/// set; they sign in with it themselves.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.phone = ''});

  /// What was already typed, without the +265.
  final String phone;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> with _Form {
  late final _phone = TextEditingController(text: widget.phone);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _ask() => send(
    () => context.act.forgotPassword(fullPhone(_phone.text)),
    then: () {
      if (_sent) toast(context, 'If the number is verified, a code is coming');
      setState(() => _sent = true);
    },
  );

  void _save() => send(
    () => context.act.resetPassword(
      fullPhone(_phone.text),
      _code.text,
      _password.text,
    ),
    then: () => Navigator.pop(context, true),
  );

  @override
  Widget build(BuildContext context) {
    if (!_sent) {
      return page(
        title: 'Forgot password',
        intro:
            'We’ll text a 6-digit code to your number, if you have verified '
            'it.',
        fields: [PhoneField(controller: _phone, onChanged: changed)],
        action: 'Send code',
        onAction: phoneOk(_phone.text) ? _ask : null,
      );
    }
    final ready = _code.text.length == 6 && newPasswordOk(_password.text);
    return page(
      title: 'Choose a new password',
      intro:
          'If ${fullPhone(_phone.text)} is verified, a code is on its way. '
          'Changing your password signs you out everywhere.',
      fields: [
        CodeField(controller: _code, onChanged: changed),
        PasswordField(
          controller: _password,
          hint: 'New password',
          fresh: true,
          onChanged: changed,
          onSubmitted: ready ? _save : null,
        ),
      ],
      action: 'Change password',
      onAction: ready ? _save : null,
      below: [
        const SizedBox(height: 8),
        SwButton(
          'Send another code',
          kind: BtnKind.quiet,
          onPressed: busy ? null : _ask,
        ),
      ],
    );
  }
}
