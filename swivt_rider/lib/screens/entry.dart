import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/map.dart';
import '../widgets/loader.dart';
import '../widgets/ui.dart';
import 'shell.dart';

// Splash → sign in → code → app.  Or: become a rider → code → under review → app.

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 2600), () {
      if (!mounted) return;
      // A saved session (see Vault) skips straight to work.
      Navigator.of(context).pushReplacement(
        fadeRoute(
          context.act.signedIn ? const ShellScreen() : const WelcomeScreen(),
        ),
      );
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: const Center(child: SwivtLoader(height: 48, caption: 'RIDER')),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                const Positioned.fill(child: MapArt(progress: 0.55)),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Sw.bg.withValues(alpha: 0), Sw.bg],
                        stops: const [0.6, 1],
                      ),
                    ),
                  ),
                ),
                // A scrim under the status bar so the logo never sits on a map label.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: pad.top + 96,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Sw.bg, Sw.bg.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: pad.top + 16,
                  left: Sw.pad,
                  child: Row(
                    children: [
                      const SwLogo(height: 22),
                      const SizedBox(width: 8),
                      Text('RIDER', style: T.caps.tint(Sw.text2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(Sw.pad, 8, Sw.pad, pad.bottom + 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Deliver food across Lilongwe', style: T.display),
                const SizedBox(height: 8),
                Text(
                  'Pick the hours you ride. See the pay before you accept, and cash out to mobile money',
                  style: T.body,
                ),
                const SizedBox(height: 24),
                SwButton(
                  'Sign in',
                  onPressed: () => go(context, const LoginScreen()),
                ),
                const SizedBox(height: 8),
                SwButton(
                  'Become a rider',
                  kind: BtnKind.secondary,
                  onPressed: () => go(context, const ApplyScreen()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared phone-number field with Malawi validation.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.autofocus = false,
    this.error,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final String? error;

  static String digits(TextEditingController c) =>
      c.text.replaceAll(RegExp(r'\D'), '');
  static bool prefixOk(String d) => RegExp(r'^(99|98|88|89)').hasMatch(d);
  static bool valid(String d) => d.length == 9 && prefixOk(d);
  static String? errorFor(String d) => d.length >= 2 && !prefixOk(d)
      ? 'Use an Airtel (99, 98) or TNM (88, 89) number'
      : null;

  @override
  Widget build(BuildContext context) {
    return SwField(
      controller: controller,
      hint: '99 123 4567',
      prefix: Padding(
        padding: const EdgeInsets.only(left: 18, right: 6),
        child: Center(
          widthFactor: 1,
          child: Text('+265', style: T.label.regular.fig.tint(Sw.text2)),
        ),
      ),

      keyboardType: TextInputType.phone,
      autofocus: autofocus,
      errorText: error ?? errorFor(digits(controller)),
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(9),
      ],
      onChanged: onChanged,
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ctrl = TextEditingController();
  bool _busy = false;

  String get _digits => PhoneField.digits(_ctrl);

  Future<void> _send() async {
    setState(() => _busy = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _busy = false);
    final digits = _digits;
    go(
      context,
      OtpScreen(
        phone: phoneFormat(digits),
        onVerified: (c) {
          c.act.signIn(digits);
          Navigator.of(c).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const ShellScreen()),
            (_) => false,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          children: [
            const SizedBox(height: 8),
            const Align(alignment: Alignment.centerLeft, child: BackChip()),
            const SizedBox(height: 24),
            Text('Sign in', style: T.display),
            const SizedBox(height: 8),
            Text(
              'Use the number you registered with. We\'ll text you a 6-digit code',
              style: T.body,
            ),
            const SizedBox(height: 28),
            PhoneField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            SwButton(
              'Send code',
              loading: _busy,
              onPressed: PhoneField.valid(_digits) ? _send : null,
            ),
            const SizedBox(height: 8),
            SwButton(
              'New here? Become a rider',
              kind: BtnKind.quiet,
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const ApplyScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone, required this.onVerified});
  final String phone;
  final void Function(BuildContext context) onVerified;
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const demoCode = '123456';
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _checking = false;
  int _resendIn = 30;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _t?.cancel();
    _resendIn = 30;
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (_ctrl.text != demoCode) {
      setState(() {
        _checking = false;
        _error = 'That code doesn\'t match. Check the SMS and try again';
        _ctrl.clear();
      });
      return;
    }
    widget.onVerified(context);
  }

  @override
  void dispose() {
    _t?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _ctrl.text;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              const BackChip(),
              const SizedBox(height: 24),
              Text('Enter the code', style: T.display),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  style: T.body,
                  children: [
                    const TextSpan(text: 'Sent by SMS to '),
                    TextSpan(
                      text: widget.phone,
                      style: T.body.tint(Sw.text).fig,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              GestureDetector(
                onTap: _focus.requestFocus,
                child: Stack(
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < 6; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: AnimatedContainer(
                              duration: Sw.fast,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Sw.surface2,
                                borderRadius: BorderRadius.circular(
                                  Sw.rControl,
                                ),
                                border: Border.all(
                                  color: _error != null
                                      ? Sw.danger.withValues(alpha: 0.6)
                                      : i == code.length
                                      ? Sw.text3
                                      : Sw.line,
                                ),
                              ),
                              child: Text(
                                i < code.length ? code[i] : '',
                                style: T.title.fig,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0,
                        child: TextField(
                          controller: _ctrl,
                          focusNode: _focus,
                          autofocus: true,
                          showCursor: false,
                          enableInteractiveSelection: false,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          onChanged: (v) {
                            setState(() => _error = null);
                            if (v.length == 6 && !_checking) _verify();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null) Text(_error!, style: T.meta.tint(Sw.danger)),
              if (_checking)
                Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text('Checking the code', style: T.meta),
                  ],
                ),
              const SizedBox(height: 4),
              Text('Demo code: $demoCode', style: T.meta),
              const Spacer(),
              Center(
                child: _resendIn > 0
                    ? Text(
                        'Resend code in 0:${two(_resendIn)}',
                        style: T.small.fig,
                      )
                    : TextButton(
                        onPressed: () {
                          _startTimer();
                          toast(context, 'New code sent to ${widget.phone}');
                        },
                        child: Text('Resend code', style: T.label),
                      ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// The application to ride: who you are, what you ride, where you get paid.
class ApplyScreen extends StatefulWidget {
  const ApplyScreen({super.key});
  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _plate = TextEditingController();
  final _id = TextEditingController();
  Vehicle _vehicle = Vehicle.motorbike;
  String? _area;
  Payout _payout = Payout.airtel;
  bool _agreed = false;
  bool _tried = false;
  final _uploaded = <String>{};

  static const _docs = ['National ID', 'Rider licence', 'Vehicle photo'];

  @override
  void dispose() {
    for (final c in [_name, _phone, _plate, _id]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _nameErr => _name.text.trim().split(RegExp(r'\s+')).length < 2
      ? 'Add your first and last name'
      : null;
  String? get _phoneErr => PhoneField.valid(PhoneField.digits(_phone))
      ? null
      : 'Enter a 9-digit Airtel or TNM number';
  String? get _plateErr =>
      _vehicle == Vehicle.bicycle ||
          RegExp(
            r'^[A-Z]{1,3} ?\d{1,5}$',
          ).hasMatch(_plate.text.trim().toUpperCase())
      ? null
      : 'Use the plate as written, for example LL 4521';
  String? get _idErr =>
      RegExp(r'^[A-Z0-9]{8}$').hasMatch(_id.text.trim().toUpperCase())
      ? null
      : 'National ID numbers have 8 letters and digits';
  String? get _areaErr => _area == null ? 'Choose where you\'ll ride' : null;
  String? get _docsErr =>
      _uploaded.length < _needed.length ? 'Add a photo of each document' : null;
  List<String> get _needed =>
      _vehicle == Vehicle.bicycle ? ['National ID', 'Vehicle photo'] : _docs;

  bool get _ok =>
      [
        _nameErr,
        _phoneErr,
        _plateErr,
        _idErr,
        _areaErr,
        _docsErr,
      ].every((e) => e == null) &&
      _agreed;

  void _submit() {
    setState(() => _tried = true);
    if (!_ok) {
      toast(
        context,
        _agreed
            ? 'Fix the fields marked in red'
            : 'Agree to the rider terms to apply',
      );
      return;
    }
    final digits = PhoneField.digits(_phone);
    go(
      context,
      OtpScreen(
        phone: phoneFormat(digits),
        onVerified: (c) {
          c.act.apply(
            name: _name.text.trim(),
            digits: digits,
            vehicle: _vehicle,
            plate: _vehicle == Vehicle.bicycle
                ? 'No plate'
                : _plate.text.trim().toUpperCase(),
            nationalId: _id.text.trim().toUpperCase(),
            area: _area!,
            payoutTo: _payout,
          );
          Navigator.of(c).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const ReviewScreen()),
            (_) => false,
          );
        },
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(t, style: T.small),
  );

  @override
  Widget build(BuildContext context) {
    String? e(String? err) => _tried ? err : null;
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TopBar('Become a rider'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 140),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'It takes about 5 minutes. We check your documents within a day',
                              style: T.body,
                            ),
                            _label('Full name'),
                            SwField(
                              controller: _name,
                              hint: 'As on your national ID',
                              textCapitalization: TextCapitalization.words,
                              errorText: e(_nameErr),
                              onChanged: (_) => setState(() {}),
                            ),
                            _label('Mobile number'),
                            PhoneField(
                              controller: _phone,
                              error: e(_phoneErr),
                              onChanged: (_) => setState(() {}),
                            ),
                            _label('National ID number'),
                            SwField(
                              controller: _id,
                              hint: '8 letters and digits',
                              textCapitalization: TextCapitalization.characters,
                              errorText: e(_idErr),
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(8),
                              ],
                              onChanged: (_) => setState(() {}),
                            ),
                            _label('What you ride'),
                            SwSegment(
                              options: [
                                for (final v in Vehicle.values) v.label,
                              ],
                              index: _vehicle.index,
                              onChanged: (i) => setState(() {
                                _vehicle = Vehicle.values[i];
                                _uploaded.removeWhere(
                                  (d) => !_needed.contains(d),
                                );
                              }),
                            ),
                            if (_vehicle != Vehicle.bicycle) ...[
                              _label('Number plate'),
                              SwField(
                                controller: _plate,
                                hint: 'LL 4521',
                                textCapitalization:
                                    TextCapitalization.characters,
                                errorText: e(_plateErr),
                                onChanged: (_) => setState(() {}),
                              ),
                            ],
                            _label('Where you\'ll ride'),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final a in lilongweAreas)
                                  SwChip(
                                    a,
                                    selected: _area == a,
                                    onTap: () => setState(() => _area = a),
                                  ),
                              ],
                            ),
                            if (e(_areaErr) != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  _areaErr!,
                                  style: T.meta.tint(Sw.danger),
                                ),
                              ),
                            _label('Documents'),
                            for (final d in _needed)
                              OptionRow(
                                leading: _uploaded.contains(d)
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.photo_camera_outlined,
                                title: d,
                                subtitle: _uploaded.contains(d)
                                    ? 'Photo added'
                                    : 'Tap to take a photo',
                                square: true,
                                selected: _uploaded.contains(d),
                                onTap: () => setState(() {
                                  _uploaded.contains(d)
                                      ? _uploaded.remove(d)
                                      : _uploaded.add(d);
                                }),
                              ),
                            if (e(_docsErr) != null)
                              Text(_docsErr!, style: T.meta.tint(Sw.danger)),
                            _label('Get paid to'),
                            for (final p in Payout.values)
                              OptionRow(
                                leading: Icons.phone_android_rounded,
                                title: p.label,
                                subtitle: 'The number above',
                                selected: _payout == p,
                                onTap: () => setState(() => _payout = p),
                              ),
                            const SizedBox(height: 12),
                            OptionRow(
                              title: 'I agree to the rider terms',
                              subtitle:
                                  'Including the cash handling and safety rules',
                              square: true,
                              selected: _agreed,
                              onTap: () => setState(() => _agreed = !_agreed),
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
          BottomCta(child: SwButton('Apply', onPressed: _submit)),
        ],
      ),
    );
  }
}

/// The application is being checked. Approval is simulated by the store.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final approved = s.application == Application.approved;
    final first = s.name.split(' ').first;
    final steps = [
      ('Application received', true),
      ('Documents checked', approved),
      ('Account ready', approved),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sw.pad, 40, Sw.pad, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                approved
                    ? 'You\'re in, $first'
                    : 'Thanks, $first. We\'re checking',
                style: T.display,
              ),
              const SizedBox(height: 8),
              Text(
                approved
                    ? 'Your documents are verified. Go online when you\'re ready to ride'
                    : 'We look at your documents and call you if anything is missing. This usually takes less than a day',
                style: T.body,
              ),
              const SizedBox(height: 32),
              for (final (label, done) in steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: done ? Sw.accent : Sw.text4,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        label,
                        style: done ? T.label : T.label.regular.tint(Sw.text3),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              if (!approved)
                Center(
                  child: Text(
                    'Demo: approval arrives in a few seconds',
                    style: T.meta,
                  ),
                ),
              const SizedBox(height: 12),
              SwButton(
                approved ? 'Start riding' : 'Waiting for review',
                onPressed: approved
                    ? () => Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const ShellScreen()),
                        (_) => false,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
