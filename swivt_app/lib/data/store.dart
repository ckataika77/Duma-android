import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/format.dart';
import 'api.dart';
import 'catalog.dart';
import 'fake_data.dart';
import 'models.dart';
import 'orders.dart';
import 'trip.dart';
import 'vault.dart';

enum AddResult { added, otherRestaurant }

/// The single source of app state. What an account holds (orders, the cart,
/// addresses) is the API's; this keeps the copy that screens show.
class AppStore extends ChangeNotifier {
  // ───────────────────────── Session
  String language = 'English';
  bool onboarded = false;
  bool signedIn = false;
  String name = '';
  String phone = '';

  /// The account's email, empty when it has none.
  String email = '';
  DateTime? birthday;

  /// The API access token; null when nobody is signed in.
  String? _token;

  /// Whether the API has confirmed [phone] belongs to this customer.
  bool phoneVerified = false;
  bool emailVerified = false;

  /// False for someone who only ever signed in with Google.
  bool hasPassword = true;

  /// The profile picture, a cropped JPEG in the app's documents folder.
  String? photoPath;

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
    onboarded = v[Vault.onboarded] == 'true';
    phone = v[Vault.phone] ?? phone;
    final token = v[Vault.token];
    _token = token != null && token.isNotEmpty ? token : null;
    signedIn = _token != null && v[Vault.signedIn] == 'true';
    name = v[Vault.name] ?? name;
    email = v[Vault.email] ?? email;
    final photo = v[Vault.photo];
    photoPath = photo != null && photo.isNotEmpty && File(photo).existsSync()
        ? photo
        : null;
    language = v[Vault.language] ?? language;
    try {
      addresses.addAll([
        for (final a in jsonDecode(v[Vault.addresses] ?? '[]') as List)
          Address.fromJson(a as Map<String, dynamic>),
      ]);
      selectedAddressId = v[Vault.address];
      favourites.addAll(
        (jsonDecode(v[Vault.favourites] ?? '[]') as List).cast<String>(),
      );
    } catch (e) {
      debugPrint('Saved places unreadable: $e');
    }
  }

  void _saveSession() => Vault.writeAll({
    Vault.theme: themeMode.name,
    Vault.onboarded: '$onboarded',
    Vault.signedIn: '$signedIn',
    Vault.phone: phone,
    Vault.token: _token ?? '',
    Vault.name: name,
    Vault.email: email,
    Vault.photo: photoPath ?? '',
    Vault.language: language,
    Vault.addresses: jsonEncode(addresses),
    Vault.address: selectedAddressId ?? '',
    Vault.favourites: jsonEncode([...favourites]),
  });

  void setLanguage(String value) {
    language = value;
    _saveSession();
    notifyListeners();
  }

  void finishOnboarding() {
    onboarded = true;
    _saveSession();
    notifyListeners();
  }

  /// Signs in with the customer's number and password. Throws what
  /// [apiSend] throws.
  Future<void> signIn(String phoneNumber, String password) => _authenticate(
    'auth/login',
    {'identifier': phoneNumber, 'password': password},
  );

  /// Creates an account and signs in to it. Throws what [apiSend] throws.
  Future<void> register(String name, String phoneNumber, String password) =>
      _authenticate('auth/register', {
        'name': name,
        'phone': phoneNumber,
        'password': password,
        'password_confirmation': password,
      });

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    final reply = await apiSend(
      'POST',
      path,
      body: {
        ...body,
        'phone_country': 'MW',
        'device_name': 'DumaBuy ${Platform.operatingSystem} app',
      },
    );
    final data = reply['data'] as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>;
    final oldPhone = phone;
    _applyUser(user);
    // These are kept on this phone only, so they must not carry over to
    // someone else's account.
    if (phone != oldPhone) {
      birthday = null;
      if (photoPath != null) setPhoto(null);
      favourites.clear();
      // What someone added before their first sign-in is their own.
      if (oldPhone.isNotEmpty) {
        addresses.clear();
        selectedAddressId = null;
      }
    }
    _token = (data['token'] as Map<String, dynamic>)['access_token'] as String;
    signedIn = true;
    _saveSession();
    notifyListeners();
    unawaited(_syncAccount());
  }

  /// Brings in what the account keeps, adding what was made before signing in.
  Future<void> _syncAccount() async {
    await loadAddresses();
    await (_saveCart(), loadOrders()).wait;
  }

  /// Changes at every sign-out, so a late answer for one customer is never
  /// shown to the next.
  int _session = 0;

  void _applyUser(Map<String, dynamic> user) {
    name = user['name'] as String;
    final number = user['phone'] as String?;
    if (number != null && number.startsWith('+265')) {
      phone = phoneFormat(number.substring(4));
    }
    phoneVerified = user['phone_verified_at'] != null;
    email = user['email'] as String? ?? '';
    emailVerified = user['email_verified_at'] != null;
    hasPassword = user['has_password'] as bool? ?? true;
  }

  /// Asks for something of the signed-in customer's. Throws what [apiSend]
  /// throws, after signing out if the API has ended the session.
  Future<Map<String, dynamic>> account(
    String method,
    String path, [
    Map<String, dynamic>? body,
    String? key,
  ]) async {
    final token = _token;
    try {
      return await apiSend(method, path, body: body, token: token, key: key);
    } on ApiException catch (e) {
      if (e.status == 401 && token != null && _token == token) signOut();
      rethrow;
    }
  }

  /// Confirms a [code] sent for a number or email, and keeps what changed.
  /// Throws what [account] throws.
  Future<void> confirmCode(String path, String code) async {
    final reply = await account('POST', path, {'code': code});
    _applyUser(reply['data'] as Map<String, dynamic>);
    _saveSession();
    notifyListeners();
  }

  /// Sends a reset code to [phoneNumber], if an account has verified it. The
  /// API answers the same either way. Throws what [apiSend] throws.
  Future<void> forgotPassword(String phoneNumber) => apiSend(
    'POST',
    'auth/password/forgot',
    body: {'identifier': phoneNumber, 'phone_country': 'MW'},
  );

  /// Sets a new password, which signs the account out everywhere. Throws what
  /// [apiSend] throws.
  Future<void> resetPassword(
    String phoneNumber,
    String code,
    String password,
  ) => apiSend(
    'POST',
    'auth/password/reset',
    body: {
      'identifier': phoneNumber,
      'phone_country': 'MW',
      'code': code,
      'password': password,
      'password_confirmation': password,
    },
  );

  /// Re-reads the signed-in customer, signing out if the API has ended the
  /// session. Offline, the saved details stay.
  Future<void> refreshProfile() async {
    final token = _token;
    if (token == null) return;
    try {
      final reply = await apiSend('GET', 'me', token: token);
      if (_token != token) return;
      _applyUser(reply['data'] as Map<String, dynamic>);
      _saveSession();
      notifyListeners();
      await _syncAccount();
    } on ApiException catch (e) {
      if (e.status == 401 && _token == token) signOut();
    } catch (e) {
      debugPrint('Profile refresh failed: $e');
    }
  }

  void signOut() {
    final token = _token;
    if (token != null) {
      // Signing out must work offline too, so this phone doesn't wait.
      apiSend('POST', 'auth/logout', token: token).then(
        (_) {},
        onError: (Object e) => debugPrint('API sign-out failed: $e'),
      );
    }
    _token = null;
    phoneVerified = false;
    emailVerified = false;
    signedIn = false;
    _session++;
    _emptyCart();
    _forgetSavedCart();
    // The account keeps its addresses; only where the phone is stays.
    addresses.removeWhere((a) => a.id != 'current');
    if (address == null) selectedAddressId = addresses.firstOrNull?.id;
    // The next person on this phone must not see any of this.
    orders.clear();
    ordersRead = moreOrders = false;
    ordersError = null;
    notifications.clear();
    _plans.clear();
    _saveSession();
    notifyListeners();
  }

  /// Saves the name to the customer's account; the API has nowhere for a
  /// birthday yet, so that stays on this phone. Throws what [account] throws.
  Future<void> updateProfile({required String name, DateTime? birthday}) async {
    if (_token != null && name != this.name) {
      await account('PATCH', 'me', {'name': name});
    }
    this.name = name;
    this.birthday = birthday;
    _saveSession();
    notifyListeners();
  }

  /// Sets or clears the profile picture, deleting the one it replaces.
  void setPhoto(String? path) {
    final old = photoPath;
    photoPath = path;
    if (old != null && old != path) {
      File(old).delete().catchError((_) => File(old));
    }
    _saveSession();
    notifyListeners();
  }

  // ───────────────────────── Addresses
  final addresses = <Address>[];
  String? selectedAddressId;

  Address? get address {
    for (final a in addresses) {
      if (a.id == selectedAddressId) return a;
    }
    return null;
  }

  void selectAddress(String id) {
    selectedAddressId = id;
    _saveSession();
    notifyListeners();
  }

  /// Saves [a] to the account, or on this phone before signing in, and
  /// delivers there. Where the phone is stays on the phone. Throws what
  /// [account] throws.
  Future<Address> saveAddress(Address a) async {
    if (signedIn && a.id != 'current' && a.at != null) {
      final id = a.apiId;
      final reply = await (id == null
          ? account('POST', 'me/addresses', a.toApi())
          : account('PATCH', 'me/addresses/$id', a.toApi()));
      a = Address.fromApi(reply['data'] as Map<String, dynamic>);
    }
    _keepAddress(a);
    return a;
  }

  void _keepAddress(Address a) {
    final i = addresses.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      addresses[i] = a;
    } else {
      addresses.add(a);
    }
    selectedAddressId = a.id;
    _saveSession();
    notifyListeners();
  }

  /// Throws what [account] throws.
  Future<void> deleteAddress(String id) async {
    if (signedIn && int.tryParse(id) != null) {
      try {
        await account('DELETE', 'me/addresses/$id');
      } on ApiException catch (e) {
        // Already deleted, on another device.
        if (e.status != 404) rethrow;
      }
    }
    addresses.removeWhere((a) => a.id == id);
    if (selectedAddressId == id) {
      selectedAddressId = addresses.isEmpty ? null : addresses.first.id;
    }
    _saveSession();
    notifyListeners();
  }

  /// Makes [id] the address a new phone starts with. Throws what [account]
  /// throws.
  Future<void> setDefaultAddress(String id) async {
    await account('PUT', 'me/addresses/$id/default');
    await loadAddresses();
  }

  /// Reads the account's addresses, first adding any saved on this phone
  /// before signing in. Offline, the ones already here stay.
  Future<void> loadAddresses() async {
    if (!signedIn) return;
    final session = _session;
    try {
      for (final a in [...addresses]) {
        if (a.apiId != null || a.id == 'current' || a.at == null) continue;
        final reply = await account('POST', 'me/addresses', a.toApi());
        if (session != _session) return;
        final saved = Address.fromApi(reply['data'] as Map<String, dynamic>);
        final i = addresses.indexWhere((x) => x.id == a.id);
        if (i >= 0) addresses[i] = saved;
        if (selectedAddressId == a.id) selectedAddressId = saved.id;
      }
    } catch (e) {
      // The account is full, or the API can't be reached: it stays here.
      debugPrint('Address not added to the account: $e');
    }
    try {
      final list = (await account('GET', 'me/addresses'))['data'] as List;
      if (session != _session) return;
      final saved = [
        for (final j in list) Address.fromApi(j as Map<String, dynamic>),
      ];
      addresses
        ..removeWhere((a) => a.apiId != null)
        ..addAll(saved);
      if (address == null) {
        selectedAddressId =
            (saved.where((a) => a.isDefault).firstOrNull ??
                    addresses.firstOrNull)
                ?.id;
      }
      _saveSession();
      notifyListeners();
    } catch (e) {
      debugPrint('Addresses not read: $e');
    }
  }

  // ───────────────────────── Favourites and search
  final favourites = <String>{};
  bool isFavourite(String id) => signedIn && favourites.contains(id);
  void toggleFavourite(String id) {
    favourites.contains(id) ? favourites.remove(id) : favourites.add(id);
    _saveSession();
    notifyListeners();
  }

  // ───────────────────────── Cart
  Restaurant? cartRestaurant;

  /// Whether Home lists places that deliver, or ones to pick up from.
  Fulfilment browsing = Fulfilment.delivery;

  /// How the cart will reach the customer.
  Fulfilment mode = Fulfilment.delivery;

  /// When the cart is for. Null is as soon as possible.
  DateTime? when;

  /// Times chosen at places that nothing was added from yet.
  final _plans = <String, DateTime>{};

  bool _holds(Restaurant r) =>
      cart.isNotEmpty &&
      cartRestaurant?.id == r.id &&
      cartRestaurant?.branchPath == r.branchPath;

  /// When food from [r] would be for: the cart's time if that is where it is
  /// from, otherwise the one chosen on its page.
  DateTime? whenFor(Restaurant r) {
    if (_holds(r)) return when;
    final plan = _plans[r.branchPath];
    return plan != null && plan.isAfter(DateTime.now()) ? plan : null;
  }

  Fulfilment modeFor(Restaurant r) => _holds(r) ? mode : browsing;

  /// Orders from [r] for [at], or as soon as possible. Gives what went wrong,
  /// or null.
  Future<String?> setWhen(Restaurant r, DateTime? at) {
    final held = _holds(r);
    if (held) {
      when = at;
    } else if (at == null) {
      _plans.remove(r.branchPath);
    } else {
      _plans[r.branchPath!] = at;
    }
    notifyListeners();
    return held ? _saveCart() : Future.value();
  }

  void setMode(Fulfilment value) {
    if (mode == value) return;
    mode = value;
    notifyListeners();
    _saveCart();
  }

  /// Reads the restaurants that deliver to the chosen address, or that food
  /// can be picked up from around it, and their menus. False when the server
  /// couldn't be reached; what was on screen stays.
  Future<bool> refreshCatalog() async {
    try {
      final c = await fetchCatalog(address?.at ?? homePin, browsing);
      // The hosted API has no restaurants yet. Until it first sends some, the
      // bundled brands stay; after that, none means none deliver here.
      if (c.restaurants.isEmpty && identical(restaurants, demoRestaurants)) {
        return true;
      }
      final before = cartRestaurant;
      final cartMenu = before == null ? <MenuItem>[] : itemsFor(before.id);
      restaurants = c.restaurants;
      menu = c.menu;
      categories = c.categories;
      otherRestaurants = [];
      if (before != null) {
        // The fee and minimum may differ for a new address. Another branch
        // of the same restaurant is another kitchen, so the cart stays put.
        cartRestaurant =
            restaurants
                .where(
                  (r) => r.id == before.id && r.branchPath == before.branchPath,
                )
                .firstOrNull ??
            before;
        if (!restaurants.any((r) => r.id == before.id)) {
          otherRestaurants = [before];
          menu = [...menu, ...cartMenu];
        }
      }
      notifyListeners();
      if (!_cartRead) unawaited(_saveCart());
      return true;
    } catch (e) {
      debugPrint('Catalogue failed: $e');
      return false;
    }
  }

  final cart = <CartLine>[];
  Coupon? coupon;

  /// What the restaurant should know about the whole order.
  String note = '';

  /// Empty until the API has offers.
  final coupons = <Coupon>[];

  int get cartCount => cart.fold(0, (a, l) => a + l.qty);
  int get subtotal => cart.fold(0, (a, l) => a + l.total);
  int qtyOf(String itemId) =>
      cart.where((l) => l.item.id == itemId).fold(0, (a, l) => a + l.qty);

  /// What the API last said about delivering this cart, and what it was asked.
  DeliveryQuote? _quote;
  (String?, LatLng)? _quoteFor;

  (String?, LatLng) get _quoteKey =>
      (cartRestaurant?.branchPath, address?.at ?? homePin);

  /// The delivery quote for this cart and address, or null until
  /// [refreshQuote] has one. The fee from the restaurant list is used then.
  DeliveryQuote? get quote => _quoteFor == _quoteKey ? _quote : null;

  /// Whether the cart's restaurant delivers to the chosen address, as far as
  /// is known.
  bool get delivers => quote?.eligible ?? true;

  /// Asks the API what delivering the cart costs now. Offline, what is known
  /// stays.
  Future<void> refreshQuote() async {
    if (signedIn && cartRestaurant?.branchId != null) {
      // The saved cart is priced for the address along with its dishes.
      _cartFresh = false;
      await _saveCart();
    }
    final r = cartRestaurant;
    final key = _quoteKey;
    if (r == null || _quoteFor == key) return;
    try {
      final q = await fetchQuote(r, key.$2);
      // Another address or restaurant was chosen meanwhile.
      if (key != _quoteKey) return;
      _quote = q;
      _quoteFor = key;
      notifyListeners();
    } catch (e) {
      debugPrint('Delivery quote failed: $e');
    }
  }

  int deliveryFee(Fulfilment m) {
    final r = cartRestaurant;
    if (r == null || m == Fulfilment.pickup) return 0;
    return delivers ? quote?.fee ?? r.deliveryFee : r.deliveryFee;
  }

  /// The least the cart's restaurant takes an order for.
  int get minOrder => mode == Fulfilment.pickup
      ? _pickupMinimum ?? 0
      : (delivers ? quote?.minOrder : null) ?? cartRestaurant?.minOrder ?? 0;

  /// The least for pickup, once the API has said.
  int? _pickupMinimum;

  /// Why the cart can't be ordered as it is, or null when nothing is wrong.
  String? get cartProblem {
    final r = cartRestaurant;
    if (r == null) return null;
    if (r.branchId == null) return 'You can’t order from ${r.name} here yet';
    if (_badTime != null) return _timeText(r, _badTime!);
    if (_branchRefusal != null) {
      final text = _refusalText(r, _branchRefusal!, mode);
      return _branchRefusal == 'closed' && when == null && r.takesLater
          ? '$text. Choose a time to order for later'
          : text;
    }
    return cart.any((l) => l.refusal != null)
        ? 'Change or remove what isn’t available to go on'
        : null;
  }

  String? _branchRefusal;

  /// Why the chosen time can't be kept, once the API has said so.
  String? _badTime;

  static String _timeText(Restaurant r, String reason) =>
      reason == 'not_offered'
      ? '${r.name} doesn’t take orders for later. Choose as soon as possible'
      : 'The time you chose isn’t available any more. Choose another';

  static String _refusalText(Restaurant r, String reason, Fulfilment mode) =>
      switch (reason) {
        'closed' => '${r.name} is closed now',
        'not_offered' =>
          mode == Fulfilment.pickup
              ? '${r.name} doesn’t offer pickup'
              : '${r.name} doesn’t deliver',
        _ => '${r.name} isn’t taking orders right now',
      };

  int discount(Fulfilment m) {
    final c = coupon;
    if (c == null || c.expired || subtotal < c.minSpend) return 0;
    return switch (c.type) {
      CouponType.percent => min(
        (subtotal * c.value / 100).round(),
        c.maxDiscount ?? 1 << 30,
      ),
      CouponType.flat => min(c.value, subtotal),
      CouponType.freeDelivery => deliveryFee(m),
    };
  }

  int total(Fulfilment m) => subtotal + deliveryFee(m) - discount(m);

  AddResult addToCart(CartLine line, {bool replace = false}) {
    final r = restaurantById(line.item.restaurantId);
    final was = cartRestaurant;
    if (cart.isNotEmpty &&
        (was?.id != r.id || was?.branchPath != r.branchPath)) {
      if (!replace) return AddResult.otherRestaurant;
      _emptyCart();
    }
    if (cart.isEmpty) {
      mode = browsing;
      when = whenFor(r);
    }
    cartRestaurant = r;
    final existing = cart.where((l) => l.key == line.key);
    if (existing.isNotEmpty) {
      existing.first.qty = min(existing.first.qty + line.qty, CartLine.maxQty);
    } else {
      cart.add(line);
    }
    notifyListeners();
    _saveCart();
    return AddResult.added;
  }

  /// Gives a line in the cart the choices of [to].
  void changeLine(CartLine line, CartLine to) {
    line
      ..size = to.size
      ..extras = to.extras
      ..note = to.note
      ..qty = to.qty
      ..priced = null
      ..refusal = null;
    notifyListeners();
    _saveCart();
  }

  void setQty(CartLine line, int qty) {
    if (qty <= 0) {
      cart.remove(line);
    } else {
      line.qty = qty;
    }
    if (cart.isEmpty) _emptyCart();
    notifyListeners();
    _saveCart();
  }

  void clearCart() {
    _emptyCart();
    notifyListeners();
    _saveCart();
  }

  void _emptyCart() {
    cart.clear();
    cartRestaurant = null;
    coupon = null;
    note = '';
    when = null;
    _totalMinor = null;
    _branchRefusal = _badTime = null;
    _pickupMinimum = null;
  }

  // ───────────────────────── The account's cart
  // The API keeps one cart per customer. Changes show here at once, then
  // [_push] sends whatever differs, one request at a time: the API numbers
  // every change, and refuses one made to an older cart.

  /// The number of the cart the API has. Null when it has none.
  int? _cartVersion;
  int? _cartBranch;
  Fulfilment? _cartMode;
  DateTime? _cartWhen;
  int? _cartId;

  /// The API's total for the cart, exactly as it gave it.
  int? _totalMinor;

  /// Each line as the API last had it: what was sent, and a copy to put back.
  final _savedLines = <int, (Json, CartLine)>{};
  Restaurant? _savedKitchen;

  /// Whether the account's cart was read since signing in.
  bool _cartRead = false;

  /// False when it should be read again before the next change.
  bool _cartFresh = false;
  Future<String?>? _saving;

  /// Waits for the last change to be saved to the account. Gives what went
  /// wrong, or null; the cart then shows what the account has.
  Future<String?> get cartSaved => _saving ?? Future.value();

  Future<String?> _saveCart() =>
      signedIn ? _saving ??= _push(_session) : Future.value();

  void _forgetSavedCart() {
    _noSavedCart();
    _savedKitchen = null;
    _cartRead = _cartFresh = false;
    _saving = null;
    mode = browsing = Fulfilment.delivery;
  }

  void _noSavedCart() {
    _cartId = _cartVersion = _cartBranch = _cartMode = _cartWhen = null;
    _savedLines.clear();
  }

  Future<String?> _push(int session) async {
    // Changes made together are sent together.
    await Future<void>.value();
    try {
      _refused = null;
      while (session == _session && await _pushOne(session)) {}
      return _refused;
    } catch (e) {
      if (session != _session) return null;
      final problem = _cartError(e);
      try {
        await _readCart(session);
      } catch (_) {
        if (session != _session) return null;
        _putCartBack();
      }
      return problem;
    } finally {
      if (session == _session) {
        _saving = null;
        notifyListeners();
      }
    }
  }

  /// Why a dish was left out while the rest were saved.
  String? _refused;

  /// The address the API works delivery out for, when it is a saved one.
  int? get _cartAddress => mode == Fulfilment.delivery ? address?.apiId : null;

  Future<Json?> _askCart(
    int session,
    String method,
    String path, [
    Json? body,
  ]) async {
    final reply = await account(method, path, body);
    if (session != _session) throw StateError('Signed out');
    return reply['data'] as Json?;
  }

  Future<Json?> _getCart(int session) {
    final at = _cartAddress;
    return _askCart(
      session,
      'GET',
      at == null ? 'cart' : 'cart?address_id=$at',
    );
  }

  /// Sends one difference between this cart and the account's. False when
  /// there is none.
  Future<bool> _pushOne(int session) async {
    if (!_cartRead) {
      await _joinCart(session);
      return true;
    }
    if (!_cartFresh) {
      final c = await _getCart(session);
      _cartFresh = true;
      if (c?['version'] == _cartVersion) {
        if (c != null) _apply(c);
      } else {
        final unsaved = _unsaved;
        await _adopt(c);
        if (unsaved) throw const ApiException(409, '', 'stale_resource');
      }
      return true;
    }
    final r = cartRestaurant;
    if (r == null || cart.isEmpty) {
      if (_cartVersion == null) return false;
      await _askCart(session, 'DELETE', 'cart', {'version': _cartVersion});
      _noSavedCart();
      return true;
    }
    final branch = r.branchId;
    // Bundled restaurants aren't in the API, so their cart stays here.
    if (branch == null) return false;

    final at = _cartAddress;
    Future<Json> send(String method, String path, [Json? body]) async =>
        (await _askCart(session, method, path, {
          'version': _cartVersion,
          ...?body,
          'address_id': ?at,
        }))!;

    if (branch != _cartBranch || mode != _cartMode || when != _cartWhen) {
      final moved = branch != _cartBranch;
      final Json reply;
      try {
        reply = await send('PUT', 'cart', {
          'branch_id': branch,
          'channel': mode.name,
          // Left out, the time stays as it is and isn't checked again.
          if (moved || when != _cartWhen) 'scheduled_for': timeToApi(when),
        });
      } on ApiException catch (e) {
        if (!moved || when == null || e.code != 'schedule_not_available') {
          rethrow;
        }
        // Only the time is the problem; the dishes can still be saved.
        _refused = _timeText(r, e.reason);
        when = null;
        return true;
      }
      if (moved) {
        // Another branch is a new, empty cart.
        _savedLines.clear();
        for (final l in cart) {
          l.id = null;
        }
        _savedKitchen = r;
      }
      _apply(reply);
      return true;
    }
    for (final id in [..._savedLines.keys]) {
      if (cart.any((l) => l.id == id)) continue;
      final reply = await send('DELETE', 'cart/lines/$id');
      _savedLines.remove(id);
      _apply(reply);
      return true;
    }
    for (final l in [...cart]) {
      final now = lineToApi(l);
      final id = l.id;
      if (id == null) {
        final copy = l.snapshot();
        final Json reply;
        try {
          reply = await send('POST', 'cart/lines', {
            'item_id': l.item.apiId,
            ...now,
          });
        } on ApiException catch (e) {
          if (e.status != 404 && e.status != 422) rethrow;
          // Only this dish is the problem; the others can still be saved.
          _refused = '${l.item.name} wasn’t added. ${_cartError(e)}';
          cart.remove(l);
          return true;
        }
        final added = [
          for (final j in reply['lines'] as List) j['id'] as int,
        ].firstWhere((x) => !_savedLines.containsKey(x));
        l.id = copy.id = added;
        _savedLines[added] = (now, copy);
        _apply(reply);
        return true;
      }
      final before = _savedLines[id]!.$1;
      final changes = {
        for (final MapEntry(:key, :value) in now.entries)
          if (jsonEncode(value) != jsonEncode(before[key])) key: value,
      };
      if (changes.isEmpty) continue;
      final copy = l.snapshot();
      final reply = await send('PATCH', 'cart/lines/$id', changes);
      _savedLines[id] = (now, copy);
      _apply(reply);
      return true;
    }
    return false;
  }

  bool get _unsaved =>
      cart.length != _savedLines.length ||
      cart.any(
        (l) =>
            l.id == null ||
            jsonEncode(lineToApi(l)) != jsonEncode(_savedLines[l.id]?.$1),
      );

  /// The first look at the account's cart. One filled before signing in is
  /// kept: it joins the account's when both are from the same branch, and
  /// takes its place otherwise.
  Future<void> _joinCart(int session) async {
    final c = await _getCart(session);
    _cartRead = _cartFresh = true;
    final r = cartRestaurant;
    if (cart.isEmpty || r == null) return _adopt(c);
    if (c == null || r.branchId == null) return;
    _cartVersion = c['version'] as int;
    _cartBranch = c['branch']['id'] as int;
    _cartMode = Fulfilment.values.byName(c['channel'] as String);
    _cartWhen = timeFromApi(c['schedule']);
    if (_cartBranch != r.branchId) return;
    _savedKitchen = r;
    final here = [...cart];
    for (final j in (c['lines'] as List).cast<Json>()) {
      final saved = lineFromApi(j, itemsFor(r.id), r);
      _savedLines[saved.id!] = (lineToApi(saved), saved.snapshot());
      final same = here.where((l) => l.id == null && l.key == saved.key);
      if (same.isEmpty) {
        cart.add(saved);
      } else {
        same.first
          ..qty = min(same.first.qty + saved.qty, CartLine.maxQty)
          ..id = saved.id;
      }
    }
    _apply(c);
  }

  Future<void> _readCart(int session) async {
    final c = await _getCart(session);
    _cartRead = _cartFresh = true;
    await _adopt(c);
  }

  /// Shows the account's cart in place of the one here.
  Future<void> _adopt(Json? c) async {
    if (c == null) {
      // A bundled restaurant's cart is only ever here.
      if (cartRestaurant?.branchId != null) _emptyCart();
      _noSavedCart();
      notifyListeners();
      return;
    }
    final session = _session;
    final channel = Fulfilment.values.byName(c['channel'] as String);
    final slug = c['restaurant']['slug'] as String;
    final branch = c['branch']['id'] as int;
    final path = '$slug/branches/$branch';
    Restaurant r;
    List<MenuItem> items;
    try {
      (r, items) = await _kitchen(slug, branch, channel);
    } catch (e) {
      debugPrint('The cart’s restaurant could not be read: $e');
      (r, items) = (_kitchenNamed(c, path), const []);
      _addKitchen(r, items);
    }
    if (session != _session) return;
    final keep = cartRestaurant?.branchPath == path;
    if (!keep) _emptyCart();
    cartRestaurant = r;
    mode = channel;
    when = timeFromApi(c['schedule']);
    cart.clear();
    _savedLines.clear();
    _savedKitchen = r;
    for (final j in (c['lines'] as List).cast<Json>()) {
      final l = lineFromApi(j, items, r);
      cart.add(l);
      _savedLines[l.id!] = (lineToApi(l), l.snapshot());
    }
    _apply(c);
    if (cart.isEmpty) _emptyCart();
  }

  /// A branch and its menu, from the list on screen or the API.
  Future<(Restaurant, List<MenuItem>)> _kitchen(
    String slug,
    int branch,
    Fulfilment channel,
  ) async {
    final path = '$slug/branches/$branch';
    final near = [
      ...restaurants,
      ...otherRestaurants,
      ?cartRestaurant,
    ].where((r) => r.branchPath == path).firstOrNull;
    if (near != null) return (near, itemsFor(near.id));
    final session = _session;
    final at = address?.at ?? homePin;
    final (r, items) = await fetchKitchen(slug, branch, at, channel);
    if (session == _session) _addKitchen(r, items);
    return (r, items);
  }

  void _addKitchen(Restaurant r, List<MenuItem> items) {
    if (restaurants.any((x) => x.id == r.id)) return;
    otherRestaurants = [r];
    menu = [...menu.where((m) => m.restaurantId != r.id), ...items];
  }

  /// The cart's restaurant when only its name is known.
  Restaurant _kitchenNamed(Json c, String path) => Restaurant(
    id: path,
    name: c['restaurant']['name'] as String,
    cuisine: '',
    area: c['branch']['name'] as String,
    about: '',
    etaMin: 20,
    etaMax: 30,
    deliveryFee: 0,
    minOrder: 0,
    distanceKm: 0,
    opens: '08:00',
    closes: '20:00',
    kind: DishKind.rice,
    categoryIds: const [],
    seed: 1,
    open: false,
    branchPath: path,
  );

  /// Takes the prices and refusals from a reply, and the cart's new number.
  void _apply(Json c) {
    _cartId = c['id'] as int?;
    _cartWhen = timeFromApi(c['schedule']);
    _cartVersion = c['version'] as int;
    _cartBranch = c['branch']['id'] as int;
    _cartMode = Fulfilment.values.byName(c['channel'] as String);
    for (final j in (c['lines'] as List).cast<Json>()) {
      final l = cart.where((l) => l.id == j['id']).firstOrNull;
      final saved = _savedLines[j['id']];
      if (l == null || saved == null) continue;
      final price = kwachaFromApi(j['unit_price_minor']);
      final refusal = (j['refusal'] as Json?)?['message'] as String?;
      saved.$2
        ..priced = price
        ..refusal = refusal;
      final now = lineToApi(l)..remove('quantity');
      final sent = {...saved.$1}..remove('quantity');
      // Not for a line that was changed again meanwhile.
      if (jsonEncode(now) != jsonEncode(sent)) continue;
      l
        ..priced = price
        ..refusal = refusal;
    }
    final quote = c['quote'] as Json?;
    _totalMinor = quote?['total_minor'] as int?;
    final time = quote?['schedule'] as Json?;
    _badTime = time?['valid'] == false
        ? time!['reason'] as String? ?? ''
        : null;
    final branch = quote?['branch'] as Json?;
    _branchRefusal = branch?['accepting'] == false
        ? branch!['reason'] as String? ?? 'closed'
        : null;
    if (_cartMode == Fulfilment.pickup) {
      _pickupMinimum = kwachaFromApi(quote?['minimum_order_minor']);
    }
    final delivery = quote?['delivery'] as Json?;
    if (delivery != null && delivery['address_id'] == address?.apiId) {
      _quote = quoteFromApi(delivery);
      _quoteFor = _quoteKey;
    }
    notifyListeners();
  }

  /// Undoes what could not be saved, when the API can't be asked either.
  void _putCartBack() {
    _cartFresh = false;
    if (!_cartRead) return;
    final saved = [for (final (_, l) in _savedLines.values) l.snapshot()];
    if (saved.isEmpty || _savedKitchen == null) {
      if (cartRestaurant?.branchId != null) _emptyCart();
      return;
    }
    cart
      ..clear()
      ..addAll(saved);
    cartRestaurant = _savedKitchen;
    mode = _cartMode ?? mode;
    when = _cartWhen;
  }

  String _cartError(Object e) {
    final r = cartRestaurant;
    if (e is! ApiException) return apiErrorText(e);
    return switch (e.code) {
      'stale_resource' =>
        'Your cart was changed on another device. Check it and try again',
      'branch_not_accepting' when r != null => _refusalText(r, e.reason, mode),
      'channel_not_offered' when r != null => _refusalText(
        r,
        'not_offered',
        mode,
      ),
      'schedule_not_available' when r != null => _timeText(r, e.reason),
      'price_changed' =>
        'The price has changed. Check the new total and order again',
      _ when e.status == 404 => 'That is no longer on the menu',
      _ => e.message,
    };
  }

  /// Returns an error message, or null when the code was applied.
  String? applyCoupon(String raw) {
    final code = raw.trim().toUpperCase();
    if (code.isEmpty) return 'Enter a code';
    final match = coupons.where((c) => c.code == code);
    if (match.isEmpty) {
      return 'We couldn\'t find that code. Check the spelling and try again';
    }
    final c = match.first;
    if (c.expired) return 'This code ended on ${dayMonth(c.expires)}';
    if (subtotal < c.minSpend) {
      return 'Spend ${mk(c.minSpend)} or more to use this code. Add ${mk(c.minSpend - subtotal)} more';
    }
    coupon = c;
    notifyListeners();
    return null;
  }

  void removeCoupon() {
    coupon = null;
    notifyListeners();
  }

  /// Orders the cart at [total], what the customer was shown, and empties it.
  /// Throws an [ApiException] that says what is in the way.
  Future<Order> checkout({
    required String phone,
    required bool online,
    required int total,
  }) async {
    final session = _session;
    final problem = await cartSaved ?? cartProblem;
    if (problem != null) throw ApiException(0, problem);
    final id = _cartId, exact = _totalMinor;
    if (id == null || exact == null || !_cartFresh) {
      unawaited(refreshQuote());
      throw const ApiException(
        0,
        'Your cart is still loading. Try again in a moment',
      );
    }
    if (kwachaFromApi(exact) != total) {
      throw const ApiException(0, '', 'price_changed').withText(_cartError);
    }
    final body = {
      'cart_id': id,
      'version': _cartVersion,
      'channel': mode.name,
      'address_id': ?_cartAddress,
      'contact_phone': phone.isEmpty ? null : phone,
      'note': note.isEmpty ? null : note,
      'scheduled_for': timeToApi(when),
      'expected_total_minor': exact,
      'payment_method': online ? 'online' : 'cash',
    };
    try {
      final reply = await _checkout.send(
        body,
        (key) => account('POST', 'checkout', body, key),
      );
      final o = Order.fromApi(reply['data'] as Json);
      if (session == _session) {
        _emptyCart();
        _noSavedCart();
        _keepOrder(o);
        notifyListeners();
      }
      return o;
    } on ApiException catch (e) {
      // Shows what changed. Without an answer the cart stays, so the same
      // order can be sent again.
      if (e.status >= 400 && e.status < 500 && session == _session) {
        _cartFresh = false;
        await _saveCart();
      }
      throw e.withText(_cartError);
    }
  }

  final _checkout = Attempt();

  // ───────────────────────── Orders
  /// The latest first. Older ones come with [loadOrders].
  final orders = <Order>[];

  /// Whether the list was read since signing in.
  bool ordersRead = false;
  bool moreOrders = false;

  /// What the last read of the list failed with.
  Object? ordersError;

  static const _ordersPage = 20;

  List<Order> get activeOrders => orders.where((o) => o.active).toList();

  /// The latest order still to be paid for.
  Order? get unpaidOrder =>
      orders.where((o) => o.status == OrderStatus.awaitingPayment).firstOrNull;
  List<Order> get pastOrders => orders.where((o) => !o.active).toList();
  Order? orderBy(String reference) =>
      orders.where((o) => o.reference == reference).firstOrNull;

  /// Where an order is from, when it is in the list on screen.
  Restaurant? placeOf(Order o) => [...restaurants, ...otherRestaurants]
      .where((r) => r.branchPath == '${o.slug}/branches/${o.branchId}')
      .firstOrNull;

  /// Reads the latest orders, or the next older ones.
  Future<void> loadOrders({bool older = false}) async {
    if (!signedIn) return;
    final session = _session;
    final page = older ? orders.length ~/ _ordersPage + 1 : 1;
    try {
      final reply = await account(
        'GET',
        'me/orders?per_page=$_ordersPage&page=$page',
      );
      if (session != _session) return;
      for (final j in reply['data'] as List) {
        _keepOrder(Order.fromApi(j as Json));
      }
      moreOrders = orders.length < (reply['meta']['total'] as int);
      ordersRead = true;
      ordersError = null;
    } catch (e) {
      if (session != _session) return;
      ordersError = e;
    }
    notifyListeners();
  }

  /// Reads everything about one order. Throws what [account] throws.
  Future<Order> readOrder(String reference) async {
    final session = _session;
    final reply = await account('GET', 'me/orders/$reference');
    final o = Order.fromApi(reply['data'] as Json);
    if (session == _session) {
      _keepOrder(o);
      notifyListeners();
    }
    return o;
  }

  void _keepOrder(Order o) {
    final i = orders.indexWhere((x) => x.reference == o.reference);
    if (i < 0) {
      orders
        ..add(o)
        ..sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return;
    }
    final before = orders[i];
    orders[i] = o.withDetailOf(before);
    if (before.status != o.status) _notify(o);
  }

  /// Does something to an order, then reads it again: the restaurant may have
  /// got there first. Throws what [account] throws.
  Future<void> _change(Order o, Future<Object?> Function() act) async {
    try {
      await act();
    } finally {
      try {
        await readOrder(o.reference);
      } catch (e) {
        debugPrint('Order not read: $e');
      }
    }
  }

  Future<void> cancelOrder(Order o, String reason) => _change(
    o,
    () => account('POST', 'me/orders/${o.reference}/cancel', {
      'reason': reason.isEmpty ? null : reason,
    }),
  );

  /// Asks DumaBuy to look at a refund the restaurant decided against.
  Future<void> disputeRefund(Order o, String reason) => _change(
    o,
    () => account('POST', 'me/orders/${o.reference}/refund-dispute', {
      'reason': reason,
    }),
  );

  final _paying = Attempt();

  /// Sends a payment request to [phone], which is approved there.
  Future<void> payOrder(Order o, Network network, String phone) =>
      _change(o, () {
        final path = 'me/orders/${o.reference}/payments';
        final body = {'network': network.api, 'phone': phone};
        return _paying.send([
          path,
          body,
        ], (key) => account('POST', path, body, key));
      });

  /// Puts a past order's dishes back in the cart, in place of what is there.
  /// Gives how many are no longer on the menu. Throws what [account] throws.
  /// With [same], for the same time and with the same note, as far as that time
  /// is still to come.
  Future<int> reorder(Order o, {bool same = false}) async {
    final lines = (o.detail ?? (await readOrder(o.reference)).detail)!.lines;
    final (r, items) = await _kitchen(o.slug, o.branchId, o.mode);
    final found = [
      for (final l in lines) lineFromApi({...l.json, 'id': 0}, items, r),
    ].where((l) => l.item.available).toList();
    if (found.isEmpty) {
      throw const ApiException(404, 'None of these dishes are on the menu now');
    }
    _emptyCart();
    cartRestaurant = r;
    mode = o.mode;
    final at = o.scheduledFor;
    when = !same
        ? whenFor(r)
        : at != null && at.isAfter(DateTime.now())
        ? at
        : null;
    if (same) note = o.detail?.note ?? '';
    cart.addAll(found.map((l) => l.copy()));
    notifyListeners();
    unawaited(_saveCart());
    return lines.length - found.length;
  }

  /// Cancels an order that isn't paid and puts its dishes back in the cart,
  /// as [reorder] does. Placing it had emptied the cart.
  Future<int> changeOrder(Order o) async {
    // It may have been paid, or have run out of time, since it was last read.
    final now = await readOrder(o.reference);
    if (now.status == OrderStatus.awaitingPayment) {
      await cancelOrder(now, '');
    } else if (now.status != OrderStatus.cancelled) {
      throw const ApiException(409, 'This order is paid, so it stays as it is');
    }
    return reorder(now, same: true);
  }

  // ───────────────────────── Notifications
  /// What happened to orders while the app was open.
  final notifications = <AppNotification>[];
  int get unread => notifications.where((n) => !n.read).length;

  void markRead(AppNotification n) {
    n.read = true;
    notifyListeners();
  }

  void markAllRead() {
    for (final n in notifications) {
      n.read = true;
    }
    notifyListeners();
  }

  void _notify(Order o) => notifications.insert(
    0,
    AppNotification(
      title: o.headline,
      body: 'Order ${o.code} from ${o.restaurant}',
      at: DateTime.now(),
      icon: o.status.failed
          ? Icons.cancel_outlined
          : o.active
          ? Icons.receipt_long_outlined
          : Icons.done_all_rounded,
      reference: o.reference,
    ),
  );
}

class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
    : super(notifier: store);

  static AppStore watch(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static AppStore read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  /// Rebuilds this widget when the store changes. Use in build.
  AppStore get store => StoreScope.watch(this);

  /// No rebuild. Use in callbacks.
  AppStore get act => StoreScope.read(this);
}
