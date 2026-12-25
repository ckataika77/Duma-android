import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/fake_data.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../utils/format.dart';
import '../widgets/art.dart';
import '../widgets/map.dart';
import '../widgets/parallax.dart';
import '../widgets/slide.dart';
import '../widgets/ui.dart';
import 'chat.dart';

/// The delivery in progress. Each stage unlocks the next only when its
/// condition is met: on site, kitchen ready, items checked, code verified, cash taken.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key});
  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  final _code = TextEditingController();
  final _sc = ScrollController();
  String? _codeError;

  @override
  void dispose() {
    _code.dispose();
    _sc.dispose();
    super.dispose();
  }

  void _call(BuildContext context, String who) {
    showSwSheet(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Call $who', style: T.heading),
            const SizedBox(height: 8),
            Text(
              'Calls go through DumaBuy, so neither of you sees the other\'s number. Calls are free for riders.',
              style: T.body,
            ),
            const SizedBox(height: 20),
            SwButton(
              'Call',
              icon: Icons.call_rounded,
              onPressed: () {
                Navigator.pop(c);
                toast(
                  context,
                  'Calling $who. Real calls work in the full version',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _chat(BuildContext context, Job j, {required bool customer}) => go(
    context,
    ChatScreen(
      threadId: customer ? 'customer' : 'kitchen',
      title: customer ? j.customer.name : j.restaurant.name,
      subtitle: j.id,
      quickReplies: customer
          ? const [
              'I\'m outside',
              'I\'m at the gate',
              'Running 5 minutes late',
              'Can you come down?',
            ]
          : const [
              'I\'m at the counter',
              'Is the order ready?',
              'Running 5 minutes late',
            ],
    ),
  );

  Future<void> _problems(BuildContext context, Job j) async {
    final s = context.act;
    final options = [
      if (j.stage == JobStage.atRestaurant) 'The kitchen is delayed',
      if (j.stage == JobStage.toCustomer || j.stage == JobStage.atCustomer)
        'I can\'t find the address',
      if (j.stage == JobStage.atCustomer) 'Customer not answering',
      'Talk to support',
    ];
    final p = await showSwSheet<String>(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('What\'s wrong?', style: T.heading),
            const SizedBox(height: 8),
            for (final o in options)
              OptionRow(
                title: o,
                selected: false,
                onTap: () => Navigator.pop(c, o),
              ),
          ],
        ),
      ),
    );
    if (p == null || !context.mounted) return;
    switch (p) {
      case 'Talk to support':
        go(
          context,
          const ChatScreen(
            threadId: 'support',
            title: 'Rider support',
            subtitle: 'Usually replies in 2 minutes',
          ),
        );
      case 'Customer not answering':
        s.customerNotAnswering();
        toast(
          context,
          'We messaged the customer. Wait up to ${Rules.waitMinutes} minutes',
        );
      default:
        s.reportProblem(p);
        _chat(context, j, customer: p != 'The kitchen is delayed');
    }
  }

  Future<void> _cancel(BuildContext context) async {
    final s = context.act;
    final reason = await showSwSheet<String>(
      context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sw.pad, 20, Sw.pad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cancel this job?', style: T.heading),
            const SizedBox(height: 4),
            Text(
              'The order goes to another rider. Frequent cancels lower your acceptance rate',
              style: T.meta,
            ),
            const SizedBox(height: 12),
            for (final r in cancelReasons)
              OptionRow(
                title: r,
                selected: false,
                onTap: () => Navigator.pop(c, r),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !context.mounted) return;
    s.cancelJob(reason);
    toast(context, 'Job cancelled. You\'re still online');
    Navigator.pop(context);
  }

  void _complete(BuildContext context) {
    final done = context.act.complete();
    if (done == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => DeliveredScreen(job: done)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final j = s.job;
    if (j == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final top = MediaQuery.paddingOf(context).top;
    final travelling =
        j.stage == JobStage.toRestaurant || j.stage == JobStage.toCustomer;
    final mapProgress = switch (j.stage) {
      JobStage.toRestaurant || JobStage.toCustomer => j.travel,
      JobStage.atRestaurant => 1.0,
      _ => 1.0,
    };
    final legKm = j.stage.beforePickup ? j.pickupKm : j.dropKm;
    final kmLeft = (1 - j.travel) * legKm;

    return Scaffold(
      body: Stack(
        children: [
          StatusScrim(
            child: ListView(
              controller: _sc,
              padding: EdgeInsets.only(
                bottom: 140 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                ParallaxHero(
                  controller: _sc,
                  height: 280 + top,
                  child: MapArt(
                    progress: j.stage == JobStage.atRestaurant
                        ? 0
                        : mapProgress,
                    pickupLeg: j.stage == JobStage.toRestaurant,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Sw.pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      Text('${j.id} · ${mk(j.pay)}', style: T.meta.fig),
                      const SizedBox(height: 4),
                      Text(j.stage.label, style: T.title),
                      const SizedBox(height: 4),
                      Text(
                        travelling
                            ? j.arrivedWhereHeading
                                  ? 'You\'re there'
                                  : '${kmLeft.toStringAsFixed(1)} km to go · about ${(kmLeft * 3).ceil()} min'
                            : j.stage == JobStage.atRestaurant
                            ? 'Collect the order and check every item'
                            : 'Hand over the food and verify the code',
                        style: T.small.fig,
                      ),
                      const SizedBox(height: 16),
                      _StageBar(j),
                      const SizedBox(height: 20),
                      _PlaceCard(
                        place: j.stage.beforePickup ? j.restaurant : j.customer,
                        kind: j.stage.beforePickup
                            ? 'Pick up from'
                            : 'Deliver to',
                        onCall: () => _call(
                          context,
                          j.stage.beforePickup
                              ? j.restaurant.name
                              : j.customer.name,
                        ),
                        onChat: () =>
                            _chat(context, j, customer: !j.stage.beforePickup),
                      ),
                      const SizedBox(height: 16),
                      ...switch (j.stage) {
                        JobStage.atRestaurant => _pickup(context, j),
                        JobStage.atCustomer => _handover(context, j),
                        _ => const <Widget>[],
                      },
                      const SizedBox(height: 12),
                      Text('ORDER', style: T.caps),
                      const SizedBox(height: 4),
                      for (final i in j.items)
                        InfoRow(
                          '${i.qty}× ${i.name}${i.detail != null ? ' · ${i.detail}' : ''}',
                          '',
                        ),
                      InfoRow(
                        'Payment',
                        j.cash ? 'Cash · ${mk(j.orderTotal)}' : 'Paid online',
                        valueColor: j.cash ? Sw.star : null,
                      ),
                      const SizedBox(height: 20),
                      Text('YOUR PAY', style: T.caps),
                      const SizedBox(height: 4),
                      InfoRow('Base', mk(j.basePay)),
                      InfoRow(
                        'Distance, ${j.dropKm.toStringAsFixed(1)} km',
                        mk(j.distancePay),
                      ),
                      if (j.tip > 0)
                        InfoRow('Tip', mk(j.tip), valueColor: Sw.success),
                      InfoRow('Total', mk(j.pay), strong: true),
                      if (j.stage.beforePickup) ...[
                        const SizedBox(height: 20),
                        SwButton(
                          'Cancel job',
                          kind: BtnKind.quiet,
                          onPressed: () => _cancel(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          BottomCta(child: _action(context, j)),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: HeroBar(
              controller: _sc,
              title: j.stage.label,
              // The stage title sits under the 20 gap and the id line.
              titleAt: 280 + top + 40 - (top + heroBarHeight),
              actions: (onImage) => [
                RoundIcon(
                  Icons.support_agent_rounded,
                  onImage: onImage,
                  tooltip: 'Report a problem',
                  onTap: () => _problems(context, j),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context, Job j) {
    final s = context.act;
    return switch (j.stage) {
      JobStage.toRestaurant => SlideToConfirm(
        j.arrivedWhereHeading ? 'Arrived at the restaurant' : 'On the way',
        onConfirm: j.arrivedWhereHeading ? s.arrivedAtRestaurant : null,
      ),
      JobStage.atRestaurant => SlideToConfirm(
        !j.kitchenReady
            ? 'Waiting for the kitchen'
            : !j.allChecked
            ? 'Check every item first'
            : !j.sealed
            ? 'Seal the bag first'
            : 'Picked up',
        onConfirm: j.kitchenReady && j.readyToLeave
            ? () {
                final err = s.pickedUp();
                if (err != null) toast(context, err);
              }
            : null,
      ),
      JobStage.toCustomer => SlideToConfirm(
        j.arrivedWhereHeading ? 'Arrived at the customer' : 'On the way',
        onConfirm: j.arrivedWhereHeading ? s.arrivedAtCustomer : null,
      ),
      JobStage.atCustomer => SlideToConfirm(
        !j.verified
            ? 'Verify the code first'
            : j.cash && !j.cashCollected
            ? 'Confirm the cash first'
            : 'Complete delivery',
        onConfirm: j.verified && (!j.cash || j.cashCollected)
            ? () => _complete(context)
            : null,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  List<Widget> _pickup(BuildContext context, Job j) {
    return [
      SwCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Show at the counter', style: T.meta),
                  const SizedBox(height: 4),
                  Text(j.id, style: T.title.fig),
                ],
              ),
            ),
            StatusPill(
              j.kitchenReady ? 'Ready' : 'Cooking · ${j.kitchenWait}s',
              tone: j.kitchenReady ? PillTone.done : PillTone.live,
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Text('Check the bag', style: T.heading),
          const Spacer(),
          Text('${j.checked.length} of ${j.items.length}', style: T.meta.fig),
        ],
      ),
      const SizedBox(height: 4),
      for (final (i, item) in j.items.indexed)
        InkWell(
          onTap: () => context.act.toggleItem(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                PlateArt(
                  kind: item.kind,
                  seed: i,
                  width: 48,
                  height: 48,
                  radius: 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${item.qty}× ${item.name}', style: T.label.regular),
                      if (item.detail != null)
                        Text(item.detail!, style: T.meta),
                    ],
                  ),
                ),
                SelectMark(selected: j.checked.contains(i), square: true),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      Text(
        'Something missing? Ask the kitchen before you leave',
        style: T.meta,
      ),
      const SizedBox(height: 12),
      SwCard(
        onTap: context.act.toggleSealed,
        child: Row(
          children: [
            Icon(Icons.inventory_2_outlined, size: 20, color: Sw.text2),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bag is sealed', style: T.label.regular),
                  Text(
                    'Closed, with cutlery inside, sitting upright in your box',
                    style: T.meta,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SelectMark(selected: j.sealed, square: true),
          ],
        ),
      ),
      const SizedBox(height: 20),
    ];
  }

  List<Widget> _handover(BuildContext context, Job j) {
    final s = context.act;
    final waited = j.waitingSince == null
        ? null
        : DateTime.now().difference(j.waitingSince!);
    return [
      if (waited != null) ...[
        SwCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Waiting for the customer', style: T.label),
                  const Spacer(),
                  Text(
                    '${waited.inMinutes}:${two(waited.inSeconds % 60)} of ${Rules.waitMinutes}:00',
                    style: T.small.fig,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              RouteMark(
                progress: (waited.inSeconds / (Rules.waitMinutes * 60)).clamp(
                  0,
                  1,
                ),
                width: double.infinity,
              ),
              const SizedBox(height: 8),
              Text(
                'If they don\'t come out, support tells you what to do with the food',
                style: T.meta,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      SwCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Handover code', style: T.label)),
                if (j.verified)
                  const StatusPill('Verified', tone: PillTone.done),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              j.verified
                  ? 'This is the right customer'
                  : 'Scan the QR code in their app, or ask for the 4-digit code',
              style: T.meta,
            ),
            if (!j.verified) ...[
              const SizedBox(height: 14),
              SwButton(
                'Scan QR code',
                icon: Icons.qr_code_scanner_rounded,
                kind: BtnKind.secondary,
                onPressed: () async {
                  final ok = await go<bool>(context, const ScanScreen());
                  if (ok == true && context.mounted) {
                    toast(context, 'Code verified');
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SwField(
                      controller: _code,
                      hint: '4-digit code',
                      keyboardType: TextInputType.number,
                      errorText: _codeError,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      onChanged: (_) => setState(() => _codeError = null),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SwButton(
                    'Check',
                    expand: false,
                    onPressed: () {
                      final err = s.verify(_code.text);
                      setState(() => _codeError = err);
                      if (err == null) FocusScope.of(context).unfocus();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Demo: the customer\'s code is ${j.code}',
                style: T.meta.fig,
              ),
            ],
          ],
        ),
      ),
      if (j.cash) ...[
        const SizedBox(height: 12),
        SwCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: OptionRow(
            title: 'I collected ${mk(j.orderTotal)} in cash',
            subtitle:
                'Count it before you confirm. It adds to your cash in hand',
            square: true,
            selected: j.cashCollected,
            onTap: () => s.setCashCollected(!j.cashCollected),
          ),
        ),
      ],
      const SizedBox(height: 20),
    ];
  }
}

class _StageBar extends StatelessWidget {
  const _StageBar(this.j);
  final Job j;

  @override
  Widget build(BuildContext context) {
    const labels = ['Restaurant', 'Pick up', 'Customer', 'Hand over'];
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: Sw.med,
                  height: 3,
                  decoration: BoxDecoration(
                    color: i < j.stage.index
                        ? Sw.text2
                        : i == j.stage.index
                        ? Sw.accent
                        : Sw.surface3,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  style: T.meta.tint(i == j.stage.index ? Sw.text : Sw.text3),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.place,
    required this.kind,
    required this.onCall,
    required this.onChat,
  });
  final Place place;
  final String kind;
  final VoidCallback onCall;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    return SwCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kind, style: T.meta),
                    const SizedBox(height: 2),
                    Text(place.name, style: T.label),
                    const SizedBox(height: 2),
                    Text('${place.address}, ${place.area}', style: T.small),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RoundIcon(
                Icons.chat_bubble_outline_rounded,
                tooltip: 'Message',
                onTap: onChat,
              ),
              const SizedBox(width: 8),
              RoundIcon(Icons.call_outlined, tooltip: 'Call', onTap: onCall),
            ],
          ),
          if (place.note != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Sw.surface2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.sticky_note_2_outlined, size: 16, color: Sw.text3),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '"${place.note}"',
                      style: T.small.tint(Sw.text),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A stand-in camera view. In this UI build the scan always succeeds.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

/// Reads the customer's hand-over QR with the camera. The code holds
/// `orderId:1234`; the 4 digits are checked against this job, so a code from
/// another order is refused and the camera keeps looking.
class _ScanScreenState extends State<ScanScreen> {
  final _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _found = false;
  String? _error;
  Timer? _clearError;

  /// The 4 digits at the end of `orderId:1234`, or null if it isn't ours.
  static String? _codeIn(String raw) {
    final m = RegExp(r'(?:^|:)(\d{4})$').firstMatch(raw.trim());
    return m?.group(1);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_found) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final code = _codeIn(raw);
      final err = code == null
          ? 'That isn\'t a DumaBuy delivery code'
          : context.act.verify(code);
      if (err == null) {
        setState(() => _found = true);
        HapticFeedback.mediumImpact();
        _camera.stop();
        Timer(const Duration(milliseconds: 700), () {
          if (mounted) Navigator.pop(context, true);
        });
        return;
      }
      HapticFeedback.heavyImpact();
      setState(() => _error = err);
      _clearError?.cancel();
      _clearError = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _error = null);
      });
      return;
    }
  }

  @override
  void dispose() {
    _clearError?.cancel();
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const box = 240.0;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _camera,
              onDetect: _onDetect,
              errorBuilder: (context, e) => _CameraProblem(e),
            ),
          ),
          // A light veil so the frame and text read over any scene.
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const TopBar('Scan the customer\'s code'),
                const Spacer(),
                Center(
                  child: SizedBox(
                    width: box,
                    height: box,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(box, box),
                          painter: _Corners(
                            _found
                                ? Sw.accent
                                : (_error != null ? Sw.danger : Sw.text),
                          ),
                        ),
                        if (_found)
                          Icon(
                            Icons.check_circle_rounded,
                            color: Sw.accentInk,
                            size: 56,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                AnimatedSwitcher(
                  duration: Sw.fast,
                  child: Text(
                    _found
                        ? 'Verified'
                        : _error ??
                              'Point the camera at the QR code in their app',
                    key: ValueKey(_found ? 'ok' : _error ?? 'hint'),
                    textAlign: TextAlign.center,
                    style: T.small.tint(_error != null ? Sw.danger : Sw.text),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(Sw.pad),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: SwButton(
                          'Enter the code instead',
                          kind: BtnKind.quiet,
                          onPressed: () => Navigator.pop(context, false),
                        ),
                      ),
                      ValueListenableBuilder(
                        valueListenable: _camera,
                        builder: (context, state, _) => RoundIcon(
                          state.torchState == TorchState.on
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          tooltip: 'Torch',
                          onTap: _camera.toggleTorch,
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

/// Shown in place of the preview when the camera can't start.
class _CameraProblem extends StatelessWidget {
  const _CameraProblem(this.e);
  final MobileScannerException e;
  @override
  Widget build(BuildContext context) {
    final denied = e.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.no_photography_outlined, size: 32, color: Sw.text2),
              const SizedBox(height: 12),
              Text(
                denied ? 'Camera access is off' : 'The camera didn\'t start',
                style: T.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                denied
                    ? 'Allow camera access for DumaBuy Rider in Settings, or enter the 4-digit code'
                    : 'Enter the 4-digit code instead',
                style: T.small,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Corners extends CustomPainter {
  _Corners(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 32.0;
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1.0, 1.0),
      (s.width, 0.0, -1.0, 1.0),
      (0.0, s.height, 1.0, -1.0),
      (s.width, s.height, -1.0, -1.0),
    ]) {
      canvas.drawLine(Offset(x, y), Offset(x + l * dx, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + l * dy), p);
    }
  }

  @override
  bool shouldRepaint(_Corners old) => old.color != color;
}

class DeliveredScreen extends StatelessWidget {
  const DeliveredScreen({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sw.pad, 40, Sw.pad, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const RouteMark(progress: 1, from: 0, width: 96),
              const SizedBox(height: 24),
              Text('Delivered', style: T.display),
              const SizedBox(height: 4),
              Text(
                '${job.id} to ${job.customer.name} in ${job.took.inMinutes} min',
                style: T.small.fig,
              ),
              const SizedBox(height: 28),
              Text('You earned', style: T.meta),
              Text(mk(job.pay), style: T.display.copyWith(fontSize: 44).fig),
              const SizedBox(height: 16),
              InfoRow('Base', mk(job.basePay)),
              InfoRow('Distance', mk(job.distancePay)),
              if (job.tip > 0)
                InfoRow(
                  'Tip from ${job.customer.name.split(' ').first}',
                  mk(job.tip),
                  valueColor: Sw.success,
                ),
              if (job.cash) ...[
                const SizedBox(height: 16),
                SwCard(
                  child: Text(
                    'You collected ${mk(job.orderTotal)} in cash. You now hold ${mk(s.cashInHand)}${s.overCashLimit ? ', over the ${mk(Rules.cashLimit)} limit. Deposit some to get cash orders again' : ''}',
                    style: T.small.fig,
                  ),
                ),
              ],
              const Spacer(),
              SwButton(
                s.online ? 'Back to orders' : 'Done',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
