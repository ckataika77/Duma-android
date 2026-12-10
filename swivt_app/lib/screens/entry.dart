import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_signin_button/flutter_signin_button.dart';

import '../data/trip.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/map.dart';
import '../widgets/signin.dart';
import '../widgets/ui.dart';
import 'addresses.dart';
import 'shell.dart';

// Splash → language → onboarding → sign in → code → location → app.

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
    // Long enough to read the logo, short enough not to make anyone wait.
    _t = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      // A saved session (see Vault) skips straight to the app.
      final s = context.act;
      final Widget next = s.signedIn || s.guest
          ? const ShellScreen()
          : s.onboarded
          ? const LoginScreen()
          : kTranslations
          ? const LanguageScreen()
          : const OnboardingScreen();
      Navigator.of(context).pushReplacement(_fromSplash(next));
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Just the logo, where and how big the phone's launch screen draws it
    // (575 px at 3x = 192 wide), so nothing jumps when Flutter takes over.
    return Scaffold(
      body: Center(
        child: Image.asset(
          Sw.isDark
              ? 'assets/brand/dumabuy_dark.png'
              : 'assets/brand/dumabuy_light.png',
          width: 192,
          semanticLabel: 'DumaBuy',
          // No pop-in if the image takes a frame to decode.
          frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
            opacity: sync || frame != null ? 1 : 0,
            duration: Sw.fast,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The app rises gently into place over the logo as it fades in.
Route<R> _fromSplash<R>(Widget screen) => PageRouteBuilder<R>(
  transitionDuration: const Duration(milliseconds: 600),
  pageBuilder: (_, _, _) => screen,
  transitionsBuilder: (_, a, _, child) {
    final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: t,
      child: ScaleTransition(
        scale: Tween(begin: 0.97, end: 1.0).animate(t),
        child: child,
      ),
    );
  },
);

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    Widget option(String name, String sub) {
      final selected = s.language == name;
      return SwCard(
        color: selected ? Sw.surface2 : Sw.surface1,
        padding: const EdgeInsets.all(18),
        onTap: () => context.act.setLanguage(name),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: T.label),
                  const SizedBox(height: 2),
                  Text(sub, style: T.meta),
                ],
              ),
            ),
            SelectMark(selected: selected),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 48),
              Text('Choose your language', style: T.display),
              const SizedBox(height: 8),
              Text('You can change this later in your account', style: T.body),
              const SizedBox(height: 32),
              option('English', 'English'),
              const SizedBox(height: 10),
              option(
                'Chichewa',
                'Chinyanja · text stays in English in this preview',
              ),
              const Spacer(),
              SwButton(
                'Continue',
                onPressed: () => go(context, const OnboardingScreen()),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Onboarding, as evens builds it: a preview card per slide, an uppercase
/// eyebrow, a two-tone headline, then dots and a swipe hint that turns into
/// "Get started" on the last slide.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final _pc = PageController();
  int _page = 0;
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();
  Timer? _nudgeTimer;

  static const _pages = [
    (
      eyebrow: 'Restaurants',
      title1: 'Order from kitchens\n',
      title2: 'near you.',
      body:
          'Verified restaurants across Lilongwe, with the delivery fee and time shown before you order.',
      tagIcon: Icons.verified_outlined,
      tag: 'Verified · Rated · Hygiene checked',
    ),
    (
      eyebrow: 'Live tracking',
      title1: 'Follow it\n',
      title2: 'to your door.',
      body:
          'See when the kitchen starts cooking, who is bringing it and where they are right now.',
      tagIcon: Icons.delivery_dining_outlined,
      tag: 'Kitchen · Rider · Your door',
    ),
    (
      eyebrow: 'Safe handover',
      title1: 'Hand over\n',
      title2: 'with a code.',
      body:
          'Your rider scans your code at the door, so your food only goes to you. Pay with Airtel Money, Mpamba or cash.',
      tagIcon: Icons.qr_code_2_rounded,
      tag: 'Code · Mobile money · Cash',
    ),
  ];

  @override
  void initState() {
    super.initState();
    // A small nudge of the first slide shows it can be swiped.
    _nudgeTimer = Timer(const Duration(milliseconds: 1600), _nudge);
  }

  Future<void> _nudge() async {
    if (!mounted || !_pc.hasClients || _page != 0) return;
    if (MediaQuery.of(context).disableAnimations) return;
    await _pc.animateTo(
      56,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || !_pc.hasClients) return;
    await _pc.animateTo(
      0,
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeInOutCubic,
    );
  }

  void _goTo(int page) {
    _nudgeTimer?.cancel();
    _pc.animateToPage(
      page,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
    );
  }

  void _done() {
    context.act.finishOnboarding();
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  void dispose() {
    _nudgeTimer?.cancel();
    _in.dispose();
    _pc.dispose();
    super.dispose();
  }

  /// Fades and lifts [child] in over part of the entrance.
  Widget _fs(double s, double e, Widget child) => AnimatedBuilder(
    animation: _in,
    builder: (_, c) {
      final t = Interval(s, e, curve: Curves.easeOutCubic).transform(_in.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 22 * (1 - t)), child: c),
      );
    },
    child: child,
  );

  Widget _preview(int i) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Sw.surface1,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Sw.lineStrong, width: 0.5),
    ),
    child: switch (i) {
      0 => Stack(
        fit: StackFit.expand,
        children: [
          const PlateArt(kind: DishKind.nsima, seed: 1),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Sw.bg.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mphika Kitchen', style: T.label),
                        Text(
                          'Malawian · 25–35 min · MK 1,500',
                          style: T.meta.fig,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.star_rounded, size: 14, color: Sw.star),
                  const SizedBox(width: 3),
                  Text('4.7', style: T.small.tint(Sw.text)),
                ],
              ),
            ),
          ),
        ],
      ),
      // A picture inside a swipeable slide, so it stays still.
      1 => const MapArt(progress: 0.55, home: homePin, interactive: false),
      _ => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Sw.warmWhite,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const QrArt('SW-ONBOARD-4821', size: 150),
          ),
          const SizedBox(height: 14),
          Text('4 8 2 1', style: T.title.fig),
          Text('Show this to your rider', style: T.meta),
        ],
      ),
    },
  );

  Widget _slide(int i) {
    final p = _pages[i];
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fs(0, 0.5, SizedBox(height: 280, child: _preview(i))),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 32, 4, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _fs(
                  0.10,
                  0.55,
                  Text(
                    p.eyebrow.toUpperCase(),
                    style: T.caps.copyWith(
                      color: Sw.accentInk,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _fs(
                  0.18,
                  0.65,
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: p.title1),
                        TextSpan(
                          text: p.title2,
                          style: TextStyle(color: Sw.accentInk),
                        ),
                      ],
                    ),
                    style: T.display.copyWith(
                      fontSize: 36,
                      letterSpacing: -1.6,
                      height: 1.04,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _fs(
                  0.26,
                  0.75,
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 330),
                    child: Text(
                      p.body,
                      style: T.body.copyWith(
                        color: Sw.text.withValues(alpha: 0.6),
                        fontSize: 14.5,
                        height: 1.55,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: Sw.glass,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Sw.lineStrong, width: 0.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(p.tagIcon, size: 13, color: Sw.accentInk),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          p.tag,
                          style: T.meta.copyWith(
                            color: Sw.text.withValues(alpha: 0.78),
                            fontWeight: FontWeight.w500,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.7, -1),
                  radius: 1.4,
                  colors: [
                    Sw.accent.withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.55],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
                  child: Row(
                    children: [
                      const SwLogo(height: 26),
                      const Spacer(),
                      TextButton(
                        onPressed: _done,
                        child: Text(
                          'Skip',
                          style: T.small.copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pc,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => _slide(i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < _pages.length; i++)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _goTo(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 12,
                                ),
                                child: AnimatedContainer(
                                  duration: Sw.fast,
                                  curve: Curves.easeOut,
                                  width: i == _page ? 18 : 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: i == _page
                                        ? Sw.accent
                                        : Sw.text.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 320),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.3),
                              end: Offset.zero,
                            ).animate(anim),
                            child: child,
                          ),
                        ),
                        child: last
                            ? SwButton(
                                'Get started',
                                key: const ValueKey('cta'),
                                icon: Icons.arrow_forward_rounded,
                                iconAfter: true,
                                onPressed: _done,
                              )
                            : GestureDetector(
                                key: const ValueKey('hint'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _goTo(_page + 1),
                                child: SizedBox(
                                  height: 54,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Swipe to explore',
                                        style: T.small.copyWith(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: Sw.text.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 15,
                                        color: Sw.text.withValues(alpha: 0.55),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 18),
                      Center(
                        child: Text(
                          'Food from kitchens across Lilongwe',
                          style: T.meta.copyWith(
                            color: Sw.text.withValues(alpha: 0.25),
                            fontSize: 11,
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
    );
  }
}

/// Sign in with a Malawi mobile number or Google. With [returnResult] it
/// pops `true` when done instead of entering the app (used from checkout).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.returnResult = false});
  final bool returnResult;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ctrl = TextEditingController();
  bool _busy = false;

  String get _digits => _ctrl.text.replaceAll(RegExp(r'\D'), '');
  bool get _prefixOk => RegExp(r'^(99|98|88|89)').hasMatch(_digits);
  bool get _valid => _digits.length == 9 && _prefixOk;
  String? get _error => _digits.length >= 2 && !_prefixOk
      ? 'Use an Airtel (99, 98) or TNM (88, 89) number'
      : null;

  Future<void> _send() async {
    setState(() => _busy = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _busy = false);
    final ok = await go<bool>(
      context,
      OtpScreen(phone: phoneFormat(_digits), returnResult: widget.returnResult),
    );
    if (ok == true && mounted && widget.returnResult) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _google() async {
    final s = context.act;
    final picked = await showSwSheet<bool>(
      context,
      builder: (c) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose an account', style: T.heading),
              const SizedBox(height: 4),
              Text('to continue to DumaBuy', style: T.meta),
              const SizedBox(height: 16),
              SwCard(
                onTap: () => Navigator.pop(c, true),
                child: Row(
                  children: [
                    Initials(s.name, size: 40, photo: s.photoPath),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: T.label),
                          Text(s.email, style: T.meta),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != true || !mounted) return;
    s.signInWithGoogle();
    if (widget.returnResult) {
      Navigator.pop(context, true);
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LocationScreen()),
        (_) => false,
      );
    }
  }

  void _guest() {
    context.act.continueAsGuest();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ShellScreen()),
      (_) => false,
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
            if (Navigator.of(context).canPop())
              const Align(alignment: Alignment.centerLeft, child: BackChip())
            else
              const SizedBox(height: 40),
            const SizedBox(height: 28),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Food from\n'),
                  TextSpan(
                    text: 'kitchens',
                    style: TextStyle(color: Sw.accentInk),
                  ),
                  TextSpan(text: ' near\nyou.'),
                ],
              ),
              style: T.display.copyWith(
                fontSize: 36,
                letterSpacing: -1.5,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Restaurants across Lilongwe, delivered by riders you can follow',
              style: T.body.copyWith(
                fontSize: 14,
                color: Sw.text.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 40),
            Text('Sign in', style: T.title),
            const SizedBox(height: 4),
            Text(
              'Enter your mobile number. We\'ll text you a 6-digit code',
              style: T.small.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 24),
            SwField(
              controller: _ctrl,
              hint: '99 123 4567',
              prefix: Padding(
                padding: const EdgeInsets.only(left: 18, right: 6),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+265',
                    style: T.label.regular.fig.tint(Sw.text2),
                  ),
                ),
              ),

              keyboardType: TextInputType.phone,

              errorText: _error,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _valid ? _send() : null,
            ),
            const SizedBox(height: 16),
            SwButton(
              'Send code',
              loading: _busy,
              onPressed: _valid ? _send : null,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: Hairline()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: T.meta),
                ),
                const Expanded(child: Hairline()),
              ],
            ),
            const SizedBox(height: 24),
            SwSignInButton(Buttons.Google, onPressed: _google),
            if (!widget.returnResult) ...[
              const SizedBox(height: 8),
              SwButton(
                'Browse as a guest',
                kind: BtnKind.quiet,
                onPressed: _guest,
              ),
            ],
            const SizedBox(height: 32),
            Text(
              'By continuing you agree to the Terms of service and Privacy policy',
              style: T.meta,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone, this.returnResult = false});
  final String phone;
  final bool returnResult;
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
    context.act.signIn(widget.phone);
    if (widget.returnResult) {
      Navigator.pop(context, true);
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LocationScreen()),
        (_) => false,
      );
    }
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

class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key});
  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  void _enter() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ShellScreen()),
      (_) => false,
    );
  }

  Future<void> _addAddress() async {
    final a = await showAddressSheet(context);
    if (a == null || !mounted) return;
    context.act.selectAddress(a.id);
    _enter();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 48),
              Text('Where should we deliver?', style: T.display),
              const SizedBox(height: 8),
              Text(
                'We use this to show restaurants that deliver to you, and what they charge',
                style: T.body,
              ),
              const SizedBox(height: 24),
              const Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(24)),
                  child: MapArt(pinOnly: true),
                ),
              ),
              const SizedBox(height: 20),
              SwButton(
                'Use my current location',
                icon: Icons.my_location_rounded,
                onPressed: _addAddress,
              ),
              const SizedBox(height: 10),
              SwButton(
                'Enter an address',
                kind: BtnKind.secondary,
                onPressed: _addAddress,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
