import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'fake_data.dart';
import 'models.dart';
import 'vault.dart';

/// Rules a live backend would enforce.
class Rules {
  static const offerSeconds = 30;
  static const cashLimit = 50000;
  static const minCashOut = 5000;
  static const waitMinutes = 5;
  // Simulated travel, in seconds per leg.
  static const toRestaurantSecs = 14;
  static const toCustomerSecs = 20;
}

/// All rider state. One instance, provided by [StoreScope].
class RiderStore extends ChangeNotifier {
  RiderStore() {
    _seed();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  late final Timer _timer;

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  // ───────────────────────────────────────── session

  bool signedIn = false;
  Application application = Application.approved;
  String name = 'Chikondi Mwale';
  String phone = '+265 99 123 4567';
  Vehicle vehicle = Vehicle.bicycle;
  String plate = 'BC 118';
  String nationalId = 'LK7Q2M9P';
  String area = 'Area 47';
  Payout payoutTo = Payout.airtel;
  String language = 'English';
  bool locationAllowed = false;
  int _approveIn = 0;

  /// Loads the saved session from the [Vault]. Call once before the app runs.
  /// Light, dark, or follow the phone. Not tied to the account.
  ThemeMode themeMode = ThemeMode.system;

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    _saveSession();
    notifyListeners();
  }

  Future<void> restore() async {
    final v = await Vault.readAll();
    themeMode =
        ThemeMode.values.asNameMap()[v[Vault.theme]] ?? ThemeMode.system;
    signedIn = v[Vault.signedIn] == 'true';
    phone = v[Vault.phone] ?? phone;
    language = v[Vault.language] ?? language;
  }

  void _saveSession() => Vault.writeAll({
    Vault.theme: themeMode.name,
    Vault.signedIn: '$signedIn',
    Vault.phone: phone,
    Vault.language: language,
  });

  void signIn(String digits) {
    phone = phoneFormat(digits);
    signedIn = true;
    application = Application.approved;
    _saveSession();
    notifyListeners();
  }

  /// A new rider applies. Review is simulated and passes after a few seconds.
  void apply({
    required String name,
    required String digits,
    required Vehicle vehicle,
    required String plate,
    required String nationalId,
    required String area,
    required Payout payoutTo,
  }) {
    this.name = name;
    phone = phoneFormat(digits);
    this.vehicle = vehicle;
    this.plate = plate;
    this.nationalId = nationalId;
    this.area = area;
    this.payoutTo = payoutTo;
    signedIn = true;
    application = Application.pending;
    _approveIn = 8;
    rating = 5.0;
    history.clear();
    ledger.clear();
    balance = 0;
    cashInHand = 0;
    notices.clear();
    for (final d in docs) {
      d.status = DocStatus.verified;
      d.expires = DateTime.now().add(const Duration(days: 365));
    }
    notifyListeners();
  }

  void signOut() {
    online = false;
    offer = null;
    signedIn = false;
    _saveSession();
    notifyListeners();
  }

  void setArea(String a) {
    area = a;
    notifyListeners();
  }

  void setPayout(Payout p) {
    payoutTo = p;
    notifyListeners();
  }

  void setLanguage(String l) {
    language = l;
    _saveSession();
    notifyListeners();
  }

  // ───────────────────────────────────────── shift

  bool online = false;
  DateTime? onlineSince;
  int onlineSecondsToday = 3 * 3600 + 25 * 60;
  int _nextOfferIn = 4;

  void allowLocation() {
    locationAllowed = true;
    notifyListeners();
  }

  /// Returns an error to show, or null when the rider is now online.
  String? goOnline() {
    if (application != Application.approved) {
      return 'You can go online once your application is approved';
    }
    if (!locationAllowed) return 'location';
    final expired = docs.where((d) => d.status == DocStatus.missing);
    if (expired.isNotEmpty) {
      return 'Upload your ${expired.first.name.toLowerCase()} to go online';
    }
    online = true;
    onlineSince = DateTime.now();
    _nextOfferIn = 4;
    notifyListeners();
    return null;
  }

  String? goOffline() {
    if (job != null) return 'Finish your current job first';
    online = false;
    offer = null;
    notifyListeners();
    return null;
  }

  // ───────────────────────────────────────── offers

  Job? offer;
  int offerLeft = 0;
  int offered = 0;
  int accepted = 0;

  bool get overCashLimit => cashInHand >= Rules.cashLimit;
  double get acceptance => offered == 0 ? 1 : accepted / offered;

  void acceptOffer() {
    final o = offer;
    if (o == null) return;
    accepted++;
    offer = null;
    job = o..times[JobStage.toRestaurant] = DateTime.now();
    notifyListeners();
  }

  void declineOffer(String reason) {
    if (offer == null) return;
    offer = null;
    _nextOfferIn = 10;
    notifyListeners();
  }

  // ───────────────────────────────────────── the job

  Job? job;

  void arrivedAtRestaurant() {
    final j = job;
    if (j == null ||
        j.stage != JobStage.toRestaurant ||
        !j.arrivedWhereHeading) {
      return;
    }
    j.stage = JobStage.atRestaurant;
    j.times[JobStage.atRestaurant] = DateTime.now();
    j.kitchenReady = j.kitchenWait == 0;
    notifyListeners();
  }

  void toggleItem(int i) {
    final j = job;
    if (j == null) return;
    j.checked.contains(i) ? j.checked.remove(i) : j.checked.add(i);
    notifyListeners();
  }

  void toggleSealed() {
    final j = job;
    if (j == null) return;
    j.sealed = !j.sealed;
    notifyListeners();
  }

  /// Error to show, or null on success.
  String? pickedUp() {
    final j = job;
    if (j == null || j.stage != JobStage.atRestaurant) return null;
    if (!j.kitchenReady) return 'The kitchen hasn\'t marked it ready yet';
    if (!j.allChecked) return 'Check every item before you leave';
    if (!j.sealed) return 'Seal the bag before you leave';
    j.stage = JobStage.toCustomer;
    j.travel = 0;
    j.times[JobStage.toCustomer] = DateTime.now();
    notifyListeners();
    return null;
  }

  void arrivedAtCustomer() {
    final j = job;
    if (j == null || j.stage != JobStage.toCustomer || !j.arrivedWhereHeading) {
      return;
    }
    j.stage = JobStage.atCustomer;
    j.times[JobStage.atCustomer] = DateTime.now();
    notifyListeners();
  }

  /// Checks the customer's code. Error to show, or null when it matches.
  String? verify(String code) {
    final j = job;
    if (j == null) return null;
    if (code.length != 4) return 'The code has 4 digits';
    if (code != j.code) {
      return 'That code doesn\'t match. Ask the customer again';
    }
    j.verified = true;
    notifyListeners();
    return null;
  }

  void scanned() {
    job?.verified = true;
    notifyListeners();
  }

  void setCashCollected(bool v) {
    job?.cashCollected = v;
    notifyListeners();
  }

  /// Finishes the delivery. Returns the finished job for the summary.
  Job? complete() {
    final j = job;
    if (j == null || !j.verified || (j.cash && !j.cashCollected)) return null;
    j.stage = JobStage.delivered;
    j.times[JobStage.delivered] = DateTime.now();
    j.customerRating = 5;
    final now = DateTime.now();
    balance += j.basePay + j.distancePay;
    ledger.insert(
      0,
      LedgerTx(
        TxKind.earning,
        'Delivery ${j.id}',
        j.restaurant.name,
        j.basePay + j.distancePay,
        now,
      ),
    );
    if (j.tip > 0) {
      balance += j.tip;
      ledger.insert(
        0,
        LedgerTx(TxKind.tip, 'Tip ${j.id}', j.customer.name, j.tip, now),
      );
    }
    if (j.cash) cashInHand += j.orderTotal;
    history.insert(0, j);
    job = null;
    _nextOfferIn = 8;
    _notify(
      'Delivered ${j.id}',
      '${mk(j.pay)} added to your balance${j.tip > 0 ? ', with a ${mk(j.tip)} tip' : ''}',
      Icons.check_circle_outline_rounded,
      jobId: j.id,
    );
    if (j.cash && overCashLimit) {
      _notify(
        'Cash limit reached',
        'You hold ${mk(cashInHand)}. Deposit cash to get cash orders again',
        Icons.payments_outlined,
      );
    }
    notifyListeners();
    return j;
  }

  /// Only before pickup. The order goes back to dispatch.
  void cancelJob(String reason) {
    final j = job;
    if (j == null || !j.stage.beforePickup) return;
    j.stage = JobStage.cancelled;
    j.cancelReason = reason;
    j.tip = 0;
    j.times[JobStage.cancelled] = DateTime.now();
    history.insert(0, j);
    job = null;
    _nextOfferIn = 12;
    notifyListeners();
  }

  void customerNotAnswering() {
    final j = job;
    if (j == null || j.waitingSince != null) return;
    j.waitingSince = DateTime.now();
    j.problem = 'Customer not answering';
    _say(
      'customer',
      'Hi, I\'m at ${j.customer.address.split(',').first}. I\'ll wait ${Rules.waitMinutes} minutes.',
      mine: true,
    );
    _replyLater('customer', 'Sorry! Coming out now', after: 10);
    notifyListeners();
  }

  void reportProblem(String p) {
    final j = job;
    if (j == null) return;
    j.problem = p;
    if (p == 'The kitchen is delayed') {
      _say('kitchen', 'Order ${j.id} isn\'t ready yet. How long?', mine: true);
      _replyLater('kitchen', 'About 3 more minutes, sorry', after: 3);
    } else if (p == 'I can\'t find the address') {
      _say(
        'customer',
        'I can\'t find the address. Where exactly are you?',
        mine: true,
      );
      _replyLater(
        'customer',
        'Look for the ${j.customer.note ?? 'white wall near the shop'}',
        after: 4,
      );
    }
    notifyListeners();
  }

  // ───────────────────────────────────────── money

  int balance = 18450;
  int cashInHand = 32000;
  final ledger = <LedgerTx>[];

  /// Error to show, or null when the payout is sent.
  String? cashOut(int amount, Payout via) {
    if (amount < Rules.minCashOut) {
      return 'The smallest cash out is ${mk(Rules.minCashOut)}';
    }
    if (amount > balance) return 'You have ${mk(balance)} to cash out';
    balance -= amount;
    ledger.insert(
      0,
      LedgerTx(
        TxKind.payout,
        'Cash out',
        'To ${via.label}',
        -amount,
        DateTime.now(),
      ),
    );
    _notify(
      'Cash out sent',
      '${mk(amount)} is on its way to ${via.label}',
      Icons.account_balance_wallet_outlined,
    );
    notifyListeners();
    return null;
  }

  String? depositCash(int amount, Payout via) {
    if (amount <= 0) return 'Enter an amount';
    if (amount > cashInHand) return 'You hold ${mk(cashInHand)} in cash';
    final wasOver = overCashLimit;
    cashInHand -= amount;
    ledger.insert(
      0,
      LedgerTx(
        TxKind.deposit,
        'Cash deposit',
        'From ${via.label}',
        amount,
        DateTime.now(),
      ),
    );
    if (wasOver && !overCashLimit) {
      _notify(
        'Cash orders are back',
        'You\'re under the cash limit again',
        Icons.payments_outlined,
      );
    }
    notifyListeners();
    return null;
  }

  // ───────────────────────────────────────── history and stats

  final history = <Job>[];
  double rating = 4.8;
  int ratingCount = 212;

  List<Job> jobsOn(DateTime day) => history
      .where((j) => sameDay(j.offeredAt, day) && j.stage == JobStage.delivered)
      .toList();

  int earnedOn(DateTime day) => jobsOn(day).fold(0, (a, j) => a + j.pay);
  int get earnedToday => earnedOn(DateTime.now());
  int get deliveredToday => jobsOn(DateTime.now()).length;
  double get kmToday => jobsOn(DateTime.now()).fold(0.0, (a, j) => a + j.km);

  /// Oldest first, today last.
  List<(DateTime, int)> get week {
    final now = DateTime.now();
    return [
      for (var i = 6; i >= 0; i--)
        (
          now.subtract(Duration(days: i)),
          earnedOn(now.subtract(Duration(days: i))),
        ),
    ];
  }

  int get earnedThisWeek => week.fold(0, (a, d) => a + d.$2);

  // ───────────────────────────────────────── documents

  final docs = <RiderDoc>[
    RiderDoc('National ID', DocStatus.verified, expires: DateTime(2031, 4, 12)),
    RiderDoc(
      'Rider licence',
      DocStatus.expiring,
      expires: DateTime.now().add(const Duration(days: 18)),
    ),
    RiderDoc('Vehicle photo', DocStatus.verified),
    RiderDoc(
      'Police clearance',
      DocStatus.verified,
      expires: DateTime(2027, 9, 1),
    ),
  ];

  void renewDoc(RiderDoc d) {
    d.status = DocStatus.verified;
    d.expires = DateTime.now().add(const Duration(days: 365));
    _notify(
      '${d.name} renewed',
      'Thanks, it\'s valid for another year',
      Icons.verified_outlined,
    );
    notifyListeners();
  }

  // ───────────────────────────────────────── notices and chat

  final notices = <Notice>[];
  int get unread => notices.where((n) => !n.read).length;

  void markAllRead() {
    for (final n in notices) {
      n.read = true;
    }
    notifyListeners();
  }

  void _notify(String t, String b, IconData i, {String? jobId}) =>
      notices.insert(0, Notice(t, b, i, jobId: jobId));

  final _threads = <String, List<ChatMessage>>{};
  final _typing = <String>{};

  List<ChatMessage> thread(String id) => _threads[id] ??= [];
  bool typing(String id) => _typing.contains(id);

  void send(String threadId, String text) {
    _say(threadId, text, mine: true);
    final reply = switch (threadId) {
      'customer' =>
        text.contains('outside') || text.contains('gate')
            ? 'Okay, coming'
            : 'Thank you',
      'kitchen' => 'Noted, we\'re on it',
      _ =>
        'Thanks, ${name.split(' ').first}. A support agent is looking at this now',
    };
    _replyLater(threadId, reply, after: 2);
    notifyListeners();
  }

  void _say(String id, String text, {required bool mine}) =>
      thread(id).add(ChatMessage(text, mine: mine));

  void _replyLater(String id, String text, {required int after}) {
    _typing.add(id);
    Future.delayed(Duration(seconds: after), () {
      _typing.remove(id);
      _say(id, text, mine: false);
      notifyListeners();
    });
  }

  // ───────────────────────────────────────── simulation

  void _tick() {
    var changed = false;

    if (application == Application.pending && _approveIn > 0) {
      if (--_approveIn == 0) {
        application = Application.approved;
        _notify(
          'You\'re approved',
          'Welcome to DumaBuy. Go online to get orders',
          Icons.verified_outlined,
        );
        changed = true;
      }
    }

    if (online) {
      onlineSecondsToday++;
      changed = true;
    }

    final o = offer;
    if (o != null) {
      if (--offerLeft <= 0) {
        offer = null;
        _nextOfferIn = 10;
        _notify(
          'Missed an order',
          '${o.restaurant.name} went to another rider',
          Icons.timer_off_outlined,
        );
      }
      changed = true;
    } else if (online && job == null && signedIn) {
      if (--_nextOfferIn <= 0) {
        offer = makeOffer(cashAllowed: !overCashLimit);
        offerLeft = Rules.offerSeconds;
        offered++;
        changed = true;
      }
    }

    final j = job;
    if (j != null) {
      switch (j.stage) {
        case JobStage.toRestaurant when j.travel < 1:
          j.travel = (j.travel + 1 / Rules.toRestaurantSecs).clamp(0, 1);
          changed = true;
        case JobStage.toCustomer when j.travel < 1:
          j.travel = (j.travel + 1 / Rules.toCustomerSecs).clamp(0, 1);
          changed = true;
        case JobStage.atRestaurant when !j.kitchenReady:
          if (--j.kitchenWait <= 0) {
            j.kitchenReady = true;
            _notify(
              '${j.id} is ready',
              '${j.restaurant.name} packed the order',
              Icons.takeout_dining_outlined,
              jobId: j.id,
            );
          }
          changed = true;
        case JobStage.atCustomer when j.waitingSince != null:
          changed = true;
        default:
      }
    }

    if (changed) notifyListeners();
  }

  void _seed() {
    final now = DateTime.now();
    history.addAll(seedHistory(now));
    offered = 64;
    accepted = 59;
    ledger.addAll([
      LedgerTx(
        TxKind.payout,
        'Cash out',
        'To Airtel Money',
        -25000,
        now.subtract(const Duration(days: 1, hours: 3)),
      ),
      LedgerTx(
        TxKind.bonus,
        'Weekend bonus',
        '30 deliveries',
        5000,
        now.subtract(const Duration(days: 3)),
      ),
      LedgerTx(
        TxKind.deposit,
        'Cash deposit',
        'From TNM Mpamba',
        41000,
        now.subtract(const Duration(days: 4)),
      ),
    ]);
    for (final j
        in history.where((j) => j.stage == JobStage.delivered).take(6)) {
      ledger.add(
        LedgerTx(
          TxKind.earning,
          'Delivery ${j.id}',
          j.restaurant.name,
          j.basePay + j.distancePay,
          j.finishedAt,
        ),
      );
    }
    ledger.sort((a, b) => b.at.compareTo(a.at));
    notices.addAll([
      Notice(
        'Rider licence expires soon',
        'It runs out in 18 days. Renew it in Documents',
        Icons.badge_outlined,
        at: now.subtract(const Duration(hours: 2)),
      ),
      Notice(
        'Lunch peak in Area 47',
        'Most orders come in from 12:00 to 14:00',
        Icons.trending_up_rounded,
        at: now.subtract(const Duration(hours: 5)),
      )..read = true,
    ]);
  }
}

class StoreScope extends InheritedNotifier<RiderStore> {
  const StoreScope({super.key, required RiderStore store, required super.child})
    : super(notifier: store);

  static RiderStore watch(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static RiderStore read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  /// Rebuilds this widget when the store changes. Use in build.
  RiderStore get store => StoreScope.watch(this);

  /// No rebuild. Use in callbacks.
  RiderStore get act => StoreScope.read(this);
}
