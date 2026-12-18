import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/store.dart';
import 'screens/entry.dart';
import 'theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw under the status and navigation bars, so they show the app's own
  // background instead of black strips. Screens pad themselves clear of them.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final store = AppStore();
  await store.restore();
  unawaited(store.refreshProfile());
  runApp(SwivtApp(store: store));
}

class SwivtApp extends StatelessWidget {
  const SwivtApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: const _ThemedApp(title: 'DumaBuy', home: SplashScreen()),
    );
  }
}

/// Picks the palette (the saved choice, or the phone's), builds the Material
/// theme for it, and repaints every screen when it changes.
class _ThemedApp extends StatefulWidget {
  const _ThemedApp({required this.title, required this.home});
  final String title;
  final Widget home;

  @override
  State<_ThemedApp> createState() => _ThemedAppState();
}

class _ThemedAppState extends State<_ThemedApp> with WidgetsBindingObserver {
  Brightness? _applied;
  late ThemeData _theme;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  void _apply(Brightness b) {
    final first = _applied == null;
    _applied = b;
    Sw.use(b);
    _theme = buildSwivtTheme();
    final dark = b == Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        // No grey scrim behind the navigation buttons.
        systemNavigationBarContrastEnforced: false,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
    if (first) return;
    // Colours are read straight from Sw, so widgets that didn't change
    // (const ones included) must be told to build again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = switch (context.store.themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
    if (b != _applied) _apply(b);
    return MaterialApp(
      title: widget.title,
      debugShowCheckedModeBanner: false,
      theme: _theme,
      home: widget.home,
    );
  }
}
