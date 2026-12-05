import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_rider/data/models.dart';
import 'package:swivt_rider/data/store.dart';

void main() {
  testWidgets('a full job runs offer to delivered and enforces each gate', (
    tester,
  ) async {
    final s = RiderStore();
    s.signIn('991234567');

    // Location first, then online.
    expect(s.goOnline(), 'location');
    s.allowLocation();
    expect(s.goOnline(), isNull);

    // An offer arrives and counts down.
    await tester.pump(const Duration(seconds: 5));
    expect(s.offer, isNotNull);
    final left = s.offerLeft;
    await tester.pump(const Duration(seconds: 1));
    expect(s.offerLeft, left - 1);

    s.acceptOffer();
    final j = s.job!;
    expect(j.stage, JobStage.toRestaurant);
    expect(s.goOffline(), isNotNull, reason: 'no going offline mid-job');

    // Can't claim arrival before getting there.
    s.arrivedAtRestaurant();
    expect(j.stage, JobStage.toRestaurant);
    await tester.pump(const Duration(seconds: Rules.toRestaurantSecs + 1));
    s.arrivedAtRestaurant();
    expect(j.stage, JobStage.atRestaurant);

    // Pickup needs the kitchen ready and every item checked.
    j.kitchenReady = false;
    j.kitchenWait = 3;
    expect(s.pickedUp(), contains('kitchen'));
    await tester.pump(const Duration(seconds: 4));
    expect(j.kitchenReady, isTrue);
    expect(s.pickedUp(), contains('Check every item'));
    for (var i = 0; i < j.items.length; i++) {
      s.toggleItem(i);
    }
    expect(s.pickedUp(), isNull);
    expect(j.stage, JobStage.toCustomer);

    await tester.pump(const Duration(seconds: Rules.toCustomerSecs + 1));
    s.arrivedAtCustomer();
    expect(j.stage, JobStage.atCustomer);

    // Handover: wrong code, then the right one; cash must be confirmed.
    expect(s.complete(), isNull);
    expect(s.verify('12'), contains('4 digits'));
    final wrong = j.code == '0000' ? '1111' : '0000';
    expect(s.verify(wrong), contains('doesn\'t match'));
    expect(s.verify(j.code), isNull);
    final balance = s.balance;
    final cash = s.cashInHand;
    if (j.cash) {
      expect(s.complete(), isNull);
      s.setCashCollected(true);
    }
    final done = s.complete();
    expect(done, isNotNull);
    expect(done!.stage, JobStage.delivered);
    expect(s.balance, balance + j.pay);
    expect(s.cashInHand, cash + (j.cash ? j.orderTotal : 0));
    expect(s.job, isNull);
    expect(s.history.first.id, j.id);
    expect(s.goOffline(), isNull);
    s.dispose();
  });

  testWidgets('money rules: cash out minimum and balance, cash limit', (
    tester,
  ) async {
    final s = RiderStore()..signIn('881234567');
    expect(s.cashOut(Rules.minCashOut - 1, Payout.airtel), isNotNull);
    expect(s.cashOut(s.balance + 1, Payout.airtel), isNotNull);
    final b = s.balance;
    expect(s.cashOut(Rules.minCashOut, Payout.mpamba), isNull);
    expect(s.balance, b - Rules.minCashOut);

    s.cashInHand = Rules.cashLimit;
    expect(s.overCashLimit, isTrue);
    s.allowLocation();
    s.goOnline();
    await tester.pump(const Duration(seconds: 5));
    expect(s.offer!.cash, isFalse, reason: 'no cash orders over the limit');
    expect(s.depositCash(s.cashInHand + 1, Payout.airtel), isNotNull);
    expect(s.depositCash(20000, Payout.airtel), isNull);
    expect(s.overCashLimit, isFalse);
    s.dispose();
  });

  testWidgets('cancel only before pickup; missed offers expire', (
    tester,
  ) async {
    final s = RiderStore()..signIn('991234567');
    s.allowLocation();
    s.goOnline();
    await tester.pump(const Duration(seconds: 5));
    expect(s.offer, isNotNull);
    await tester.pump(const Duration(seconds: Rules.offerSeconds + 1));
    expect(s.offer, isNull, reason: 'offer timed out');

    await tester.pump(const Duration(seconds: 12));
    s.acceptOffer();
    s.cancelJob('Other');
    expect(s.job, isNull);
    expect(s.history.first.stage, JobStage.cancelled);
    s.dispose();
  });

  testWidgets('a new rider waits for approval before going online', (
    tester,
  ) async {
    final s = RiderStore();
    s.apply(
      name: 'Grace Tembo',
      digits: '881234567',
      vehicle: Vehicle.motorbike,
      plate: 'LL 4521',
      nationalId: 'AB12CD34',
      area: 'Area 25',
      payoutTo: Payout.mpamba,
    );
    s.allowLocation();
    expect(s.goOnline(), contains('approved'));
    await tester.pump(const Duration(seconds: 9));
    expect(s.application, Application.approved);
    expect(s.goOnline(), isNull);
    s.dispose();
  });
}
