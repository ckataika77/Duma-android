import 'dart:async';

import 'package:flutter/material.dart';

/// Reads something again [every] so often while its screen is in front and
/// the app is open. The API can't tell the app when an order moves, so what
/// may change has to be asked for.
class Repeat extends StatefulWidget {
  const Repeat({
    super.key,
    required this.every,
    required this.read,
    required this.child,
  });

  /// Null once nothing can change any more.
  final Duration? every;
  final Future<void> Function() read;
  final Widget child;

  @override
  State<Repeat> createState() => _RepeatState();
}

class _RepeatState extends State<Repeat> with WidgetsBindingObserver {
  Timer? _timer;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wait();
  }

  @override
  void didUpdateWidget(Repeat old) {
    super.didUpdateWidget(old);
    if (old.every != widget.every) _wait();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.every != null) _read();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _wait() {
    _timer?.cancel();
    final every = widget.every;
    if (every != null) _timer = Timer(every, _read);
  }

  Future<void> _read() async {
    _timer?.cancel();
    if (_reading) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      _reading = true;
      try {
        await widget.read();
      } catch (e) {
        debugPrint('Not read again: $e');
      }
      _reading = false;
      if (!mounted) return;
    }
    _wait();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
