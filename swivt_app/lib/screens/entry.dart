import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../data/api.dart';
import '../data/trip.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/map.dart';
import '../widgets/account_fields.dart';
import '../widgets/ui.dart';
import 'security.dart';
import 'shell.dart';

// Splash → a short intro the first time → app. Anyone can look around and fill
// a cart; sign-in comes up when something needs an account.

/// True when someone is signed in, asking them to sign in first if not.
Future<bool> needSignIn(BuildContext context) async =>
    context.act.signedIn ||
    await go<bool>(context, const LoginScreen()) == true;

/// Adds or removes a favourite, once there is an account to keep it in.
Future<void> tapFavourite(BuildContext context, String id) async {
  final store = context.act;
  final before = store.signedIn;
  if (!await needSignIn(context)) return;
  // Someone who just signed in meant to add it, and may have it already.
  if (before || !store.isFavourite(id)) store.toggleFavourite(id);
}

/// Stands in for what belongs to an account while nobody is signed in.
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: icon,
    title: title,
    body: body,
    action: SwButton(
      'Sign in',
      compact: true,
      expand: false,
      onPressed: () => needSignIn(context),
    ),
  );
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2300),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) _leave();
      });

  /// Moves on anyway if the rider can't be loaded.
  Timer? _fallback;
  bool _still = false;

  // He rides straight across, wiping the logo in as he goes. What's left of
  // [_c] is time to read it.
  static const _ride = Interval(0, 0.68);

  static const _logoWidth = 220.0;
  static const _riderSize = 260.0;

  @override
  void initState() {
    super.initState();
    _fallback = Timer(const Duration(milliseconds: 1500), _leave);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  void _ready() {
    if (!mounted || _still || _c.isAnimating || _c.isCompleted) return;
    _fallback?.cancel();
    _c.forward();
  }

  void _leave() {
    _fallback?.cancel();
    if (!mounted) return;
    final s = context.act;
    final Widget next = s.onboarded || s.signedIn
        ? const ShellScreen()
        : kTranslations
        ? const LanguageScreen()
        : const OnboardingScreen();
    Navigator.of(context).pushReplacement(_fromSplash(next));
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      Sw.isDark
          ? 'assets/brand/dumabuy_dark.png'
          : 'assets/brand/dumabuy_light.png',
      width: _logoWidth,
      semanticLabel: 'DumaBuy',
    );
    if (_still) return Scaffold(body: Center(child: logo));

    final width = MediaQuery.sizeOf(context).width;
    // Just off either edge.
    final off = (width + _riderSize) / 2;
    final rider = Lottie.asset(
      'assets/lottie/rider.json',
      width: _riderSize,
      height: _riderSize,
      // Its own clock: the wheels turn at the speed they were drawn at.
      frameRate: FrameRate.max,
      onLoaded: (_) =>
          WidgetsBinding.instance.addPostFrameCallback((_) => _ready()),
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    return Scaffold(
      body: AnimatedBuilder(
        animation: _c,
        child: rider,
        builder: (_, rider) {
          final x = off * (2 * _ride.transform(_c.value) - 1);
          // The logo's edge stays behind his body, so he does the wiping and
          // no cut-off letters ever show.
          final edge = x + _riderSize * 0.115;
          final shown = ((edge + _logoWidth / 2) / _logoWidth).clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: ClipRect(clipper: _FromLeft(shown), child: logo),
              ),
              Transform.translate(
                offset: Offset(x, 0),
                child: Center(child: rider),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Keeps the left [part] of its child.
class _FromLeft extends CustomClipper<Rect> {
  const _FromLeft(this.part);
  final double part;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * part, size.height);

  @override
  bool shouldReclip(_FromLeft old) => old.part != part;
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
          'Restaurants across Lilongwe, with the delivery fee and time shown before you order.',
      tagIcon: Icons.storefront_outlined,
      tag: 'Menus · Fees · Delivery times',
    ),
    (
      eyebrow: 'Order updates',
      title1: 'Follow it\n',
      title2: 'to your door.',
      body:
          'See when the restaurant accepts, when the kitchen starts cooking and when your food leaves.',
      tagIcon: Icons.delivery_dining_outlined,
      tag: 'Accepted · Cooking · On the way',
    ),
    (
      eyebrow: 'Now or later',
      title1: 'Pick a time,\n',
      title2: 'pay your way.',
      body:
          'Order for right now, or up to seven days ahead. Pay with Airtel Money, TNM Mpamba or cash.',
      tagIcon: Icons.schedule_rounded,
      tag: 'Schedule · Mobile money · Cash',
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
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ShellScreen()),
      (_) => false,
    );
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
          const PlateArt(kind: DishKind.chicken, seed: 1),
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
                        Text('KFC', style: T.label),
                        Text(
                          'Chicken · 20–30 min · MK 1,200',
                          style: T.meta.fig,
                        ),
                      ],
                    ),
                  ),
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
          Text('When do you want it?', style: T.label),
          const SizedBox(height: 14),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              SwChip('12:00'),
              SwChip('12:15'),
              SwChip('12:30', selected: true),
              SwChip('12:45'),
              SwChip('13:00'),
            ],
          ),
          const SizedBox(height: 22),
          Text('Airtel Money · TNM Mpamba · Cash', style: T.meta),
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

/// Sign in or sign up with a Malawi mobile number and password. Pops `true`
/// when done, back to what asked for it (see [needSignIn]).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ctrl = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;

  /// Why the API turned the last attempt down.
  String? _failure;

  bool get _valid =>
      phoneOk(_ctrl.text) &&
      (_creating
          ? _name.text.trim().isNotEmpty && newPasswordOk(_password.text)
          : _password.text.isNotEmpty);

  Future<void> _submit() async {
    if (_busy || !_valid) return;
    final s = context.act;
    final number = fullPhone(_ctrl.text);
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      if (_creating) {
        await s.register(_name.text.trim(), number, _password.text);
      } else {
        await s.signIn(number, _password.text);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = apiErrorText(e);
      });
      return;
    }
    if (_creating && mounted) await _verify(number);
    if (mounted) Navigator.pop(context, true);
  }

  /// Offers to verify a new customer's number, which is what lets them back
  /// in if they forget the password. They can still do it later.
  Future<void> _verify(String number) async {
    const path = 'me/phone/verification';
    try {
      await context.act.account('POST', path);
    } catch (e) {
      debugPrint('No verification code sent: $e');
      return;
    }
    if (!mounted) return;
    await go<bool>(
      context,
      CodeScreen(
        sentTo: number,
        path: 'me/phone/verify',
        resend: path,
        canSkip: true,
      ),
    );
  }

  Future<void> _forgot() async {
    final done = await go<bool>(
      context,
      ResetPasswordScreen(phone: _ctrl.text),
    );
    if (done != true || !mounted) return;
    setState(() {
      _password.clear();
      _failure = null;
    });
    toast(context, 'Password changed. Sign in with the new one');
  }

  void _changed(String _) => setState(() => _failure = null);

  @override
  void dispose() {
    _ctrl.dispose();
    _name.dispose();
    _password.dispose();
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
              'Restaurants across Lilongwe, delivered or ready to pick up',
              style: T.body.copyWith(
                fontSize: 14,
                color: Sw.text.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 40),
            Text(_creating ? 'Create an account' : 'Sign in', style: T.title),
            const SizedBox(height: 4),
            Text(
              _creating
                  ? 'Use your mobile number and choose a password'
                  : 'Enter your mobile number and password',
              style: T.small.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 24),
            if (_creating) ...[
              SwField(
                controller: _name,
                hint: 'Full name',
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: _changed,
              ),
              const SizedBox(height: 12),
            ],
            PhoneField(controller: _ctrl, onChanged: _changed),
            const SizedBox(height: 12),
            PasswordField(
              controller: _password,
              fresh: _creating,
              onChanged: _changed,
              onSubmitted: _submit,
            ),
            if (!_creating)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : _forgot,
                  style: TextButton.styleFrom(foregroundColor: Sw.accentInk),
                  child: const Text('Forgot password?'),
                ),
              ),
            if (_failure != null) ...[
              const SizedBox(height: 12),
              Text(_failure!, style: T.small.tint(Sw.danger)),
            ],
            const SizedBox(height: 16),
            SwButton(
              _creating ? 'Create account' : 'Sign in',
              loading: _busy,
              onPressed: _valid ? _submit : null,
            ),
            const SizedBox(height: 8),
            SwButton(
              _creating ? 'I already have an account' : 'Create an account',
              kind: BtnKind.quiet,
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _creating = !_creating;
                      _failure = null;
                    }),
            ),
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
