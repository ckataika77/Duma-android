import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/material.dart';

import '../utils/format.dart';

/// What a dish looks like on the plate; drives the drawn food art.
enum DishKind {
  nsima,
  chambo,
  grill,
  burger,
  pizza,
  chicken,
  curry,
  rice,
  salad,
  bakery,
  noodles,
  drink,
  chips,
}

class FoodCategory {
  const FoodCategory(this.id, this.name, this.icon, this.kind);
  final String id;
  final String name;
  final IconData icon;
  final DishKind kind;
}

/// What one branch asks to deliver to one address, as the API works it out.
class DeliveryQuote {
  const DeliveryQuote({
    required this.eligible,
    this.fee = 0,
    this.minOrder = 0,
  });

  /// Whether the branch delivers to the address at all.
  final bool eligible;
  final int fee;
  final int minOrder;
}

class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.area,
    required this.about,
    required this.etaMin,
    required this.etaMax,
    required this.deliveryFee,
    required this.minOrder,
    required this.distanceKm,
    required this.opens,
    required this.closes,
    required this.kind,
    required this.categoryIds,
    required this.seed,
    this.open = true,
    this.phone = '',
    this.logo,
    this.nameFont,
    this.logoBg,
    this.city = 'Lilongwe',
    this.cover,
    this.branchPath,
    this.at,
    this.delivers = true,
    this.takesLater = false,
  });

  final String id;
  final String name;
  final String cuisine;
  final String area;
  final String about;
  final int etaMin;
  final int etaMax;
  final int deliveryFee;
  final int minOrder;
  final double distanceKm;
  final String opens;
  final String closes;
  final DishKind kind;
  final List<String> categoryIds;
  final int seed;
  final bool open;
  final String phone;

  /// The kitchen's logo, an asset path or a link. Null shows its initials instead.
  final String? logo;

  /// A bundled font family for the kitchen's name on its own page, to match
  /// its brand. Null uses the app's title style.
  final String? nameFont;

  /// What the logo sits on, for logos drawn in white. Null is white.
  final Color? logoBg;
  final String city;

  /// Link to the kitchen's own photo. Null shows a stock one for [kind].
  final String? cover;

  /// Where the API keeps the branch that delivers, under `catalog/restaurants/`.
  /// Null for a bundled restaurant.
  final String? branchPath;

  /// Where the kitchen is. Null for a bundled restaurant, or a branch without
  /// a location.
  final LatLng? at;

  /// False while browsing for pickup a place that doesn't deliver here.
  final bool delivers;

  /// Whether it takes orders for a chosen time.
  final bool takesLater;

  /// The branch's number in the API. Null for a bundled restaurant.
  int? get branchId => int.tryParse(branchPath?.split('/').last ?? '');

  bool get freeDelivery => delivers && deliveryFee == 0;

  /// What getting the food costs, in a few words.
  String get feeText => !delivers
      ? 'Pickup only'
      : freeDelivery
      ? 'Free delivery'
      : '${mk(deliveryFee)} delivery';

  /// Up to two initials from the name, for when there is no logo.
  String get initials => name
      .split(RegExp(r'[\s&]+'))
      .where((w) => w.isNotEmpty && w[0].toUpperCase() != w[0].toLowerCase())
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();

  String get eta => '$etaMin–$etaMax min';
  String get address => area == city ? city : '$area, $city';
}

class Option {
  const Option(this.name, [this.price = 0, this.id]);
  final String name;
  final int price;

  /// The API's number for it. Null on a bundled dish.
  final int? id;
}

/// Choices that go together, such as sides: at least [min] and at most [max]
/// of them.
class OptionGroup {
  const OptionGroup(
    this.name,
    this.options, {
    this.id,
    this.min = 0,
    required this.max,
  });
  final int? id;
  final String name;
  final int min;
  final int max;
  final List<Option> options;

  /// What the customer may pick, as in "Choose up to 3".
  String get rule => min == 0
      ? (max == 1 ? 'Optional' : 'Optional, up to $max')
      : min == max
      ? 'Choose $min'
      : 'Choose $min to $max';
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.restaurantId,
    required this.section,
    required this.name,
    required this.description,
    required this.price,
    required this.kind,
    required this.seed,
    this.wasPrice,
    this.popular = false,
    this.available = true,
    this.vegetarian = false,
    this.spicy = false,
    this.allergens = const [],
    this.sizes = const [],
    this.extras = const [],
    this.image,
    this.apiId,
    this.variantId,
    this.defaultSize,
    this.groups = const [],
  });

  final String id;

  /// The API's number for the dish. Null on a bundled one.
  final int? apiId;

  /// What is ordered when there are no [sizes] to choose from.
  final int? variantId;

  /// The size the restaurant suggests. Null means the first.
  final Option? defaultSize;

  /// What the restaurant asks or offers with the dish.
  final List<OptionGroup> groups;

  final String restaurantId;
  final String section;
  final String name;
  final String description;

  /// Price of the default size. Sizes and extras add to it.
  final int price;
  final DishKind kind;
  final int seed;
  final int? wasPrice;
  final bool popular;
  final bool available;
  final bool vegetarian;
  final bool spicy;
  final List<String> allergens;
  final List<Option> sizes;

  /// Additions to a bundled dish; the API's come in [groups].
  final List<Option> extras;

  /// Every group of choices, whichever kind of dish this is.
  List<OptionGroup> get choices => [
    ...groups,
    if (extras.isNotEmpty) OptionGroup('Extras', extras, max: extras.length),
  ];

  /// Link to the dish's own photo. Null shows a stock one for [kind].
  final String? image;

  int get dealPercent =>
      wasPrice == null ? 0 : (100 - price * 100 / wasPrice!).round();
}

class CartLine {
  CartLine({
    required this.item,
    this.size,
    this.extras = const [],
    this.qty = 1,
    this.note = '',
    this.id,
    this.priced,
    this.refusal,
  });

  /// The most of one dish the API takes in a line.
  static const maxQty = 50;

  /// The longest note the API takes with a dish.
  static const maxNote = 200;

  final MenuItem item;
  Option? size;
  List<Option> extras;
  int qty;
  String note;

  /// The line's number in the cart the API keeps. Null until it is saved.
  int? id;

  /// What the API charges for one, once it has said.
  int? priced;

  /// Why the API won't take this line as it is, such as sold out.
  String? refusal;

  int get unit =>
      priced ??
      item.price +
          (size?.price ?? 0) +
          extras.fold<int>(0, (a, e) => a + e.price);
  int get total => unit * qty;

  /// Same dish with the same choices merges into one line.
  String get key =>
      [item.id, size?.name ?? '', ...extras.map((e) => e.name), note].join('|');

  String get detail =>
      [if (size != null) size!.name, ...extras.map((e) => e.name)].join(' · ');

  /// The same choices as a new line, not yet saved.
  CartLine copy() =>
      CartLine(item: item, size: size, extras: extras, qty: qty, note: note);

  /// The same line, for putting a change back.
  CartLine snapshot() => copy()
    ..id = id
    ..priced = priced
    ..refusal = refusal;
}

class Address {
  const Address({
    required this.id,
    required this.label,
    required this.line,
    required this.area,
    this.city = 'Lilongwe',
    this.landmark = '',
    this.note = '',
    this.isDefault = false,
    this.at,
  });

  /// The API's number once saved to the account. `current` is where the phone
  /// is, and one starting with `a` was saved on this phone before signing in.
  final String id;
  final String label;
  final String line;
  final String area;
  final String city;
  final String landmark;
  final String note;

  /// The one to deliver to on a phone that hasn't chosen yet.
  final bool isDefault;

  /// The API's number. Null while it is only on this phone.
  int? get apiId => int.tryParse(id);

  /// The pin the user placed.
  final LatLng? at;

  factory Address.fromJson(Map<String, dynamic> j) => Address(
    id: j['id'] as String,
    label: j['label'] as String,
    line: j['line'] as String,
    area: j['area'] as String,
    city: j['city'] as String? ?? 'Lilongwe',
    landmark: j['landmark'] as String? ?? '',
    note: j['note'] as String,
    isDefault: j['default'] == true,
    at: j['lat'] == null
        ? null
        : LatLng(j['lat'] as double, j['lng'] as double),
  );

  /// Reads one from `me/addresses`.
  factory Address.fromApi(Map<String, dynamic> j) {
    final line = j['address_line'] as String;
    final area = j['area'] as String;
    return Address(
      id: '${j['id']}',
      label: j['label'] as String,
      // Saved as the area when the map had no name for the spot.
      line: line == area ? '' : line,
      area: area,
      city: j['city'] as String,
      landmark: j['landmark'] as String? ?? '',
      note: j['delivery_instructions'] as String? ?? '',
      isDefault: j['is_default'] as bool,
      at: LatLng(
        (j['latitude'] as num).toDouble(),
        (j['longitude'] as num).toDouble(),
      ),
    );
  }

  /// What `me/addresses` is sent. Needs a pin.
  Map<String, dynamic> toApi() {
    String cut(String text, int most) =>
        text.length > most ? text.substring(0, most).trim() : text;
    double six(double d) => double.parse(d.toStringAsFixed(6));
    return {
      'label': cut(label, 40),
      'address_line': cut(line.isEmpty ? area : line, 200),
      'area': cut(area, 80),
      'city': cut(city, 80),
      'landmark': landmark.isEmpty ? null : cut(landmark, 200),
      'delivery_instructions': note.isEmpty ? null : cut(note, 200),
      'latitude': six(at!.latitude),
      'longitude': six(at!.longitude),
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'line': line,
    'area': area,
    'city': city,
    'landmark': landmark,
    'note': note,
    'default': isDefault,
    'lat': at?.latitude,
    'lng': at?.longitude,
  };

  /// The place as the user sees it: the spot's name or road from the map,
  /// and its area. Plot and gate details live in [note], for the rider.
  // "Pinned location" was saved by older builds when no street was found.
  String get full =>
      line.isEmpty || line == 'Pinned location' ? area : '$line, $area';
}

enum CouponType { percent, flat, freeDelivery }

class Coupon {
  const Coupon({
    required this.code,
    required this.title,
    required this.type,
    required this.value,
    required this.minSpend,
    required this.expires,
    this.maxDiscount,
  });

  final String code;
  final String title;
  final CouponType type;
  final int value;
  final int minSpend;
  final DateTime expires;
  final int? maxDiscount;

  bool get expired => DateTime.now().isAfter(expires);
}

enum Fulfilment { delivery, pickup }

class AppNotification {
  AppNotification({
    required this.title,
    required this.body,
    required this.at,
    required this.icon,
    this.reference,
    this.read = false,
  });
  final String title;
  final String body;
  final DateTime at;
  final IconData icon;

  /// The order it is about.
  final String? reference;
  bool read;
}

class Faq {
  const Faq(this.q, this.a);
  final String q;
  final String a;
}
