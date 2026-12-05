import 'dart:math';

import 'models.dart';

/// Kitchens riders collect from. Same names as the customer app.
const kitchens = <(Place, List<JobItem>)>[
  (
    Place(
      'Mphika Kitchen',
      'Area 47',
      'Shop 4, Sector 3 market',
      note: 'Collect at the side window',
    ),
    [
      JobItem('Nsima with beef stew', 2, DishKind.nsima),
      JobItem('Nsima with chambo', 1, DishKind.chambo, 'Large · Chips'),
      JobItem('Thobwa', 2, DishKind.drink),
      JobItem('Mandasi, 4 pieces', 1, DishKind.bakery),
    ],
  ),
  (
    Place('Chambo & Co.', 'Area 10', 'Plot 10/312, off Mzimba Street'),
    [
      JobItem('Whole chambo, grilled', 1, DishKind.chambo),
      JobItem('Rice with greens', 1, DishKind.rice),
      JobItem('Fanta passion', 2, DishKind.drink),
    ],
  ),
  (
    Place('Stack Burger Co.', 'City Centre', 'Unit 6, Capital City mall'),
    [
      JobItem('Double stack', 1, DishKind.burger, 'No onions'),
      JobItem('Loaded chips', 1, DishKind.chips),
      JobItem('Chicken burger', 1, DishKind.burger),
    ],
  ),
  (
    Place(
      'Kuku Corner',
      'Area 3',
      'Kamuzu Procession Road, next to the fuel station',
    ),
    [
      JobItem('Quarter chicken and chips', 2, DishKind.chicken),
      JobItem('Coleslaw', 1, DishKind.salad),
    ],
  ),
  (
    Place('Masala Lane', 'Old Town', 'Plot 2/118, Kenyatta Road'),
    [
      JobItem('Chicken curry', 1, DishKind.curry),
      JobItem('Vegetable biryani', 1, DishKind.rice),
      JobItem('Garlic naan', 2, DishKind.bakery),
    ],
  ),
  (
    Place('Wood Oven Pizza', 'Area 12', 'Plot 12/45, Chilambula Road'),
    [
      JobItem('Margherita, large', 1, DishKind.pizza),
      JobItem('Pepperoni, medium', 1, DishKind.pizza),
    ],
  ),
  (
    Place('Night Market Noodles', 'Area 18', 'Stand 9, Area 18 night market'),
    [
      JobItem('Beef noodles', 2, DishKind.noodles),
      JobItem('Spring rolls', 1, DishKind.bakery),
    ],
  ),
];

const customers = <(String, Place)>[
  (
    'Thoko Banda',
    Place(
      'Home',
      'Area 47',
      'Plot 47/3/221, near St. Peter\'s school',
      note: 'Green gate, ask the guard',
    ),
  ),
  (
    'Mphatso Phiri',
    Place('Work', 'City Centre', 'Development House, 3rd floor, reception'),
  ),
  (
    'Kondwani Gondwe',
    Place(
      'Home',
      'Area 43',
      'Plot 43/2/77, blue house behind the church',
      note: 'Call when you reach the church',
    ),
  ),
  (
    'Chisomo Mbewe',
    Place('Home', 'Area 25', 'Plot 25/5/140, sector 5, white wall'),
  ),
  (
    'Tadala Chirwa',
    Place(
      'Office',
      'Area 6',
      'Plot 6/99, Bridge House, ground floor',
      note: 'Leave with security if I\'m in a meeting',
    ),
  ),
];

final _r = Random(42);
var _next = 48300;

/// A new order request near the rider. [cashAllowed] is false over the cash limit.
Job makeOffer({required bool cashAllowed}) {
  final k = kitchens[_r.nextInt(kitchens.length)];
  final c = customers[_r.nextInt(customers.length)];
  final items = k.$2.take(2 + _r.nextInt(k.$2.length - 1)).toList();
  final total = 6000 + _r.nextInt(18) * 1000;
  final pickup = 0.4 + _r.nextInt(16) / 10;
  final drop = 1.2 + _r.nextInt(40) / 10;
  _next += 1 + _r.nextInt(9);
  return Job(
    id: 'SW-$_next',
    restaurant: k.$1,
    customer: Place(c.$1, c.$2.area, c.$2.address, note: c.$2.note),
    items: items,
    orderTotal: total,
    cash: cashAllowed && _r.nextInt(3) == 0,
    pickupKm: pickup,
    dropKm: drop,
    basePay: 1200,
    distancePay: (drop * 350).round() ~/ 50 * 50,
    tip: _r.nextInt(4) == 0 ? 500 : 0,
    code: (1000 + _r.nextInt(9000)).toString(),
    kitchenWait: _r.nextBool() ? 0 : 8,
  );
}

/// Finished jobs for the history and the earnings chart.
List<Job> seedHistory(DateTime now) {
  final r = Random(7);
  final out = <Job>[];
  // Today's and the last six days' jobs, about 5 a day.
  for (var day = 0; day < 7; day++) {
    final n = day == 0 ? 4 : 3 + r.nextInt(5);
    for (var i = 0; i < n; i++) {
      final k = kitchens[r.nextInt(kitchens.length)];
      final c = customers[r.nextInt(customers.length)];
      final drop = 1.2 + r.nextInt(40) / 10;
      final at = DateTime(
        now.year,
        now.month,
        now.day - day,
        day == 0 ? 8 + i * 1 : 11 + i * 2,
        r.nextInt(60),
      );
      final j = Job(
        id: 'SW-${47200 + day * 17 + i}',
        restaurant: k.$1,
        customer: Place(c.$1, c.$2.area, c.$2.address),
        items: k.$2.take(2).toList(),
        orderTotal: 6000 + r.nextInt(18) * 1000,
        cash: r.nextInt(3) == 0,
        pickupKm: 0.4 + r.nextInt(16) / 10,
        dropKm: drop,
        basePay: 1200,
        distancePay: (drop * 350).round() ~/ 50 * 50,
        tip: r.nextInt(4) == 0 ? 500 : 0,
        code: '0000',
        kitchenWait: 0,
        offeredAt: at,
        stage: day == 3 && i == 1 ? JobStage.cancelled : JobStage.delivered,
      );
      if (j.stage == JobStage.cancelled) {
        j.cancelReason = 'Restaurant closed early';
        j.tip = 0;
      } else {
        j.customerRating = r.nextInt(5) == 0 ? 4 : 5;
      }
      j.times[j.stage] = at.add(Duration(minutes: 22 + r.nextInt(18)));
      out.add(j);
    }
  }
  out.sort((a, b) => b.offeredAt.compareTo(a.offeredAt));
  return out;
}

const cancelReasons = [
  'The restaurant is closed',
  'The order is taking too long',
  'My vehicle broke down',
  'I had an accident',
  'Other',
];

const declineReasons = [
  'Too far',
  'Pay too low',
  'Taking a break',
  'Vehicle problem',
];

const lilongweAreas = [
  'Area 3',
  'Area 6',
  'Area 10',
  'Area 12',
  'Area 18',
  'Area 25',
  'Area 43',
  'Area 47',
  'City Centre',
  'Old Town',
];
