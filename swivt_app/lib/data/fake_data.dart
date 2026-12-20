import 'package:flutter/material.dart';

import 'models.dart';

// Demo content. Restaurants and menus come from the API (catalog.dart); the
// demo ones, all known brands with a logo, are shown until it has some.

/// What Home's category row offers: the API's cuisines that a restaurant near
/// the customer has, or these until it has answered. An id is a cuisine's slug.
List<FoodCategory> categories = demoCategories;

const demoCategories = <FoodCategory>[
  FoodCategory(
    'malawian',
    'Malawian',
    Icons.rice_bowl_outlined,
    DishKind.nsima,
  ),
  FoodCategory('seafood', 'Seafood', Icons.set_meal_outlined, DishKind.chambo),
  FoodCategory(
    'bbq-and-grill',
    'BBQ and Grill',
    Icons.outdoor_grill_outlined,
    DishKind.grill,
  ),
  FoodCategory(
    'burgers',
    'Burgers',
    Icons.lunch_dining_outlined,
    DishKind.burger,
  ),
  FoodCategory('pizza', 'Pizza', Icons.local_pizza_outlined, DishKind.pizza),
  FoodCategory(
    'chicken',
    'Chicken',
    Icons.kebab_dining_outlined,
    DishKind.chicken,
  ),
  FoodCategory('indian', 'Indian', Icons.soup_kitchen_outlined, DishKind.curry),
  FoodCategory(
    'bakery',
    'Bakery',
    Icons.bakery_dining_outlined,
    DishKind.bakery,
  ),
  FoodCategory('healthy', 'Healthy', Icons.eco_outlined, DishKind.salad),
  FoodCategory(
    'noodles',
    'Noodles',
    Icons.ramen_dining_outlined,
    DishKind.noodles,
  ),
];

const lilongweAreas = [
  'Area 3',
  'Area 6',
  'Area 9',
  'Area 10',
  'Area 12',
  'Area 18',
  'Area 25',
  'Area 43',
  'Area 47',
  'Area 49',
  'City Centre',
  'Old Town',
];

/// What the app shows now. Replaced together by AppStore.refreshCatalog.
List<Restaurant> restaurants = demoRestaurants;
List<MenuItem> menu = demoMenu;

/// Restaurants a saved cart came from that aren't in [restaurants], such as
/// when the address has changed since.
List<Restaurant> otherRestaurants = [];

const demoRestaurants = <Restaurant>[
  Restaurant(
    id: 'r4',
    name: 'Steers',
    cuisine: 'Burgers',
    area: 'City Centre',
    about: 'Flame-grilled burgers, ribs and chips, made to order.',
    etaMin: 20,
    etaMax: 30,
    deliveryFee: 1500,
    minOrder: 5000,
    distanceKm: 2.1,
    opens: '10:00',
    closes: '23:00',
    kind: DishKind.burger,
    categoryIds: ['burgers', 'chicken'],
    seed: 5,
    logo: 'assets/kitchens/steers.png',
  ),
  Restaurant(
    id: 'r6',
    name: 'KFC',
    cuisine: 'Chicken',
    area: 'Area 18',
    about: 'Fried chicken buckets, burgers and chips.',
    etaMin: 20,
    etaMax: 30,
    deliveryFee: 1200,
    minOrder: 4000,
    distanceKm: 1.9,
    opens: '09:00',
    closes: '22:00',
    kind: DishKind.chicken,
    categoryIds: ['chicken', 'malawian'],
    seed: 9,
    logo: 'assets/kitchens/kfc.png',
  ),
  Restaurant(
    id: 'r8',
    name: 'Starbucks',
    cuisine: 'Coffee & café',
    area: 'Area 10',
    about: 'Espresso drinks, frappuccinos, pastries and sandwiches.',
    etaMin: 15,
    etaMax: 25,
    deliveryFee: 1000,
    minOrder: 3000,
    distanceKm: 2.6,
    opens: '06:30',
    closes: '18:00',
    kind: DishKind.bakery,
    categoryIds: ['bakery'],
    seed: 7,
    logo: 'assets/kitchens/starbucks.png',
  ),
  Restaurant(
    id: 'r11',
    name: 'Kips',
    cuisine: 'Ice cream & restaurant',
    area: 'Area 3',
    about:
        'Ice cream parlour and restaurant. Soft serve, sundaes, breakfast and grills.',
    etaMin: 20,
    etaMax: 30,
    deliveryFee: 1500,
    minOrder: 4000,
    distanceKm: 3.0,
    opens: '08:00',
    closes: '21:30',
    kind: DishKind.drink,
    categoryIds: ['bakery'],
    seed: 31,
    logo: 'assets/kitchens/kips.png',
    nameFont: 'BeyondTheMountains',
  ),
  Restaurant(
    id: 'r12',
    name: 'Amaryllis Hotel',
    cuisine: 'Hotel restaurant',
    area: 'City Centre',
    about:
        'The Amaryllis Hotel kitchen: grills, curries, chambo and a Sunday buffet.',
    etaMin: 30,
    etaMax: 45,
    deliveryFee: 2000,
    minOrder: 8000,
    distanceKm: 3.4,
    opens: '06:30',
    closes: '22:30',
    kind: DishKind.grill,
    categoryIds: ['bbq-and-grill', 'malawian', 'seafood'],
    seed: 37,
    logo: 'assets/kitchens/amaryllis.png',
    logoBg: Color(0xFF1C1A22),
  ),
];

int _seed(String s) => s.codeUnits.fold(0, (a, b) => a * 31 + b) & 0x7fffffff;

MenuItem _i(
  String id,
  String r,
  String section,
  String name,
  String desc,
  int price,
  DishKind kind, {
  bool popular = false,
  bool available = true,
  bool veg = false,
  bool spicy = false,
  List<String> allergens = const [],
  List<Option> sizes = const [],
  List<Option> extras = const [],
}) => MenuItem(
  id: id,
  restaurantId: r,
  section: section,
  name: name,
  description: desc,
  price: price,
  kind: kind,
  seed: _seed(id),
  popular: popular,
  available: available,
  vegetarian: veg,
  spicy: spicy,
  allergens: allergens,
  sizes: sizes,
  extras: extras,
);

final demoMenu = <MenuItem>[
  // Every one of them sells pizza.
  for (final r in const ['r4', 'r6', 'r8', 'r11', 'r12'])
    _i(
      'pizza-$r',
      r,
      'Pizza',
      'Margherita',
      'Tomato, mozzarella and basil.',
      8500,
      DishKind.pizza,
      veg: true,
      allergens: ['gluten', 'dairy'],
      sizes: [Option('Medium'), Option('Large', 4000)],
    ),

  // Steers
  _i(
    'm30',
    'r4',
    'Burgers',
    'Classic beef burger',
    'Smashed beef patty, cheese, pickles and house sauce.',
    7000,
    DishKind.burger,
    popular: true,
    allergens: ['gluten', 'dairy'],
    sizes: [Option('Single'), Option('Double', 3000)],
    extras: [
      Option('Extra cheese', 800),
      Option('Beef bacon', 1500),
      Option('Fried egg', 600),
    ],
  ),
  _i(
    'm31',
    'r4',
    'Burgers',
    'Crispy chicken burger',
    'Buttermilk chicken thigh with slaw.',
    6500,
    DishKind.burger,
    allergens: ['gluten', 'egg'],
    extras: [Option('Extra cheese', 800)],
  ),
  _i(
    'm32',
    'r4',
    'Burgers',
    'Bean burger',
    'Spiced bean patty with avocado.',
    6000,
    DishKind.burger,
    veg: true,
    allergens: ['gluten'],
  ),
  _i(
    'm33',
    'r4',
    'Sides',
    'Loaded chips',
    'Chips with cheese sauce and chilli.',
    3500,
    DishKind.chips,
    allergens: ['dairy'],
  ),
  _i(
    'm34',
    'r4',
    'Drinks',
    'Vanilla milkshake',
    'Made with Lilongwe Dairy milk.',
    3000,
    DishKind.drink,
    allergens: ['dairy'],
  ),

  // KFC
  _i(
    'm50',
    'r6',
    'Chicken',
    'Grilled chicken and chips',
    'Flame-grilled chicken with chips and salad.',
    6000,
    DishKind.chicken,
    popular: true,
    sizes: [Option('Quarter'), Option('Half', 3500), Option('Whole', 9000)],
    extras: [Option('Swap chips for nsima'), Option('Extra peri-peri', 300)],
  ),
  _i(
    'm51',
    'r6',
    'Chicken',
    'Hot wings, 8 pieces',
    'Crisp wings in chilli glaze.',
    7000,
    DishKind.chicken,
    spicy: true,
  ),
  _i(
    'm52',
    'r6',
    'Bowls',
    'Chicken rice bowl',
    'Grilled chicken over spiced rice with beans.',
    6500,
    DishKind.rice,
  ),
  _i(
    'm53',
    'r6',
    'Sides',
    'Coleslaw',
    'Cabbage and carrot in light dressing.',
    1200,
    DishKind.salad,
    veg: true,
    allergens: ['egg'],
  ),

  // Starbucks
  _i(
    'm70',
    'r8',
    'Bakery',
    'Butter croissant',
    'Baked this morning.',
    2200,
    DishKind.bakery,
    popular: true,
    veg: true,
    allergens: ['gluten', 'dairy'],
  ),
  _i(
    'm71',
    'r8',
    'Bakery',
    'Chicken pie',
    'Chicken and mushroom in flaky pastry.',
    3000,
    DishKind.bakery,
    allergens: ['gluten', 'dairy'],
  ),
  _i(
    'm72',
    'r8',
    'Bakery',
    'Cinnamon roll',
    'With cream cheese icing.',
    2500,
    DishKind.bakery,
    veg: true,
    allergens: ['gluten', 'dairy'],
  ),
  _i(
    'm73',
    'r8',
    'Coffee',
    'Cappuccino',
    'Mzuzu arabica, double shot.',
    3000,
    DishKind.drink,
    popular: true,
    allergens: ['dairy'],
    sizes: [Option('Small'), Option('Large', 700)],
    extras: [Option('Oat milk', 500), Option('Extra shot', 600)],
  ),
  _i(
    'm74',
    'r8',
    'Bakery',
    'Banana bread',
    'A thick slice, lightly toasted.',
    2000,
    DishKind.bakery,
    veg: true,
    allergens: ['gluten', 'egg'],
  ),

  // Kips
  _i(
    'm100',
    'r11',
    'Breakfast',
    'Full breakfast',
    'Eggs, sausage, beans, toast and tomato.',
    6500,
    DishKind.bakery,
    popular: true,
    allergens: ['gluten', 'egg'],
  ),
  _i(
    'm101',
    'r11',
    'Coffee',
    'Filter coffee',
    'Mzuzu beans, bottomless before 09:00.',
    2000,
    DishKind.drink,
  ),
  // Amaryllis Hotel
  _i(
    'm110',
    'r12',
    'Mains',
    'Grilled chambo',
    'Whole Lake Malawi chambo with nsima or chips and greens.',
    14500,
    DishKind.chambo,
    popular: true,
    allergens: ['fish'],
  ),
  _i(
    'm111',
    'r12',
    'Mains',
    'Mixed grill platter',
    'Beef fillet, lamb chop, boerewors and chicken with chips.',
    22000,
    DishKind.grill,
    popular: true,
  ),
  _i(
    'm112',
    'r12',
    'Mains',
    'Chicken curry',
    'Slow-cooked curry with rice, sambals and poppadom.',
    12500,
    DishKind.curry,
    spicy: true,
  ),
];

const riders = <Rider>[
  Rider('Mphatso Phiri', 'Motorbike', 'LL 4821', '+265 99 512 3390'),
  Rider('Chikondi Mwale', 'Bicycle', 'BC 118', '+265 88 731 0045'),
  Rider('Yamikani Banda', 'Motorbike', 'LL 7730', '+265 99 204 7781'),
];

const faqs = <Faq>[
  Faq(
    'How do I pay with Airtel Money or Mpamba?',
    'Choose it at checkout. We send a payment request to your phone, and you approve it with your PIN. Your order is only placed once the payment goes through.',
  ),
  Faq(
    'What is the delivery code?',
    'Each delivery has a 4-digit code and a QR code. Your rider scans it or asks for it at the door, so your food only goes to you.',
  ),
  Faq(
    'Can I cancel an order?',
    'Yes, until the restaurant accepts it. After that the kitchen has started, so contact support and we will help.',
  ),
  Faq(
    'Something is missing from my order',
    'Open the order, tap Report a problem and choose the missing items. Refunds go to your DumaBuy wallet, usually within 15 minutes.',
  ),
  Faq(
    'How do points work?',
    'You earn 1 point for every MK 100 you spend on delivered orders. 500 points turn into MK 2,500 of wallet credit.',
  ),
];

Restaurant restaurantById(String id) =>
    restaurants.followedBy(otherRestaurants).firstWhere((r) => r.id == id);

List<MenuItem> itemsFor(String restaurantId) =>
    menu.where((m) => m.restaurantId == restaurantId).toList();

FoodCategory categoryById(String id) =>
    categories.firstWhere((c) => c.id == id);

/// The icon and photo for a cuisine, by its slug.
FoodCategory categoryFor(String slug, String name) {
  final like = const {
    'african': 'malawian',
    'cafe': 'bakery',
    'desserts': 'bakery',
    'vegetarian': 'healthy',
    'vegan': 'healthy',
    'chinese': 'noodles',
    'italian': 'pizza',
    'fast-food': 'burgers',
  }[slug];
  final known = demoCategories.where((c) => c.id == (like ?? slug)).firstOrNull;
  return FoodCategory(
    slug,
    name,
    known?.icon ?? Icons.restaurant_rounded,
    known?.kind ?? DishKind.rice,
  );
}
