import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/format.dart';
import 'api.dart';
import 'catalog.dart';
import 'fake_data.dart';
import 'models.dart';
import 'trip.dart';
import 'vault.dart';

enum AddResult { added, otherRestaurant }

class PlaceResult {
  const PlaceResult({this.order, this.error});
  final Order? order;
  final String? error;
}

/// The single source of app state. Every rule a backend would enforce
/// (cart, coupons, payment, order lifecycle, refunds) is enforced here, and
/// a one-second ticker moves orders through their real stages.
class AppStore extends ChangeNotifier {
  AppStore() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  late final Timer _ticker;
  final _rnd = Random(48);
  final _timers = <Timer>[];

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
  final notifyPrefs = <String, bool>{
    'Offers and deals': true,
    'SMS updates': false,
    'Email receipts': true,
  };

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
    await _saveCart();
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
  ]) async {
    final token = _token;
    try {
      return await apiSend(method, path, body: body, token: token);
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
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    orders.clear();
    notifications.clear();
    tickets.clear();
    _threads.clear();
    typing.clear();
    payMethods.clear();
    preferredPayId = null;
    wallet = points = 0;
    walletTx.clear();
    pointsTx.clear();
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

  void setPref(String key, bool value) {
    notifyPrefs[key] = value;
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

  // ───────────────────────── Saved payment methods
  final payMethods = <SavedPay>[];
  String? preferredPayId;

  SavedPay? get preferredPay =>
      payMethods.where((p) => p.id == preferredPayId).firstOrNull;

  /// Saves a mobile money number. Returns an error message, or null.
  String? addMobileMoney(PayMethod method, String number) {
    if (payMethods.any((p) => p.method == method && p.number == number)) {
      return '$number is already saved for ${method.label}';
    }
    final p = SavedPay(
      id: 'p${DateTime.now().millisecondsSinceEpoch}',
      method: method,
      number: number,
    );
    payMethods.add(p);
    preferredPayId ??= p.id;
    notifyListeners();
    return null;
  }

  void setPreferredPay(String id) {
    preferredPayId = id;
    notifyListeners();
  }

  void removePayMethod(String id) {
    payMethods.removeWhere((p) => p.id == id);
    if (preferredPayId == id) preferredPayId = payMethods.firstOrNull?.id;
    notifyListeners();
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
  bool cutlery = false;
  String kitchenNote = '';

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
    if (_branchRefusal != null) return _refusalText(r, _branchRefusal!, mode);
    return cart.any((l) => l.refusal != null)
        ? 'Change or remove what isn’t available to go on'
        : null;
  }

  String? _branchRefusal;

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
    if (cart.isEmpty) mode = browsing;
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
    cutlery = false;
    kitchenNote = '';
    _branchRefusal = null;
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
    _cartVersion = _cartBranch = _cartMode = null;
    _savedLines.clear();
    _savedKitchen = null;
    _cartRead = _cartFresh = false;
    _saving = null;
    mode = browsing = Fulfilment.delivery;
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
      _cartVersion = _cartBranch = _cartMode = null;
      _savedLines.clear();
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

    if (branch != _cartBranch || mode != _cartMode) {
      final moved = branch != _cartBranch;
      final reply = await send('PUT', 'cart', {
        'branch_id': branch,
        'channel': mode.name,
      });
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
      _cartVersion = _cartBranch = _cartMode = null;
      _savedLines.clear();
      notifyListeners();
      return;
    }
    final session = _session;
    final channel = Fulfilment.values.byName(c['channel'] as String);
    final slug = c['restaurant']['slug'] as String;
    final branch = c['branch']['id'] as int;
    final path = '$slug/branches/$branch';
    final near = [
      ...restaurants,
      ...otherRestaurants,
      ?cartRestaurant,
    ].where((r) => r.branchPath == path).firstOrNull;
    var r = near;
    var items = near == null ? const <MenuItem>[] : itemsFor(near.id);
    if (r == null) {
      final at = address?.at ?? homePin;
      try {
        (r, items) = await fetchKitchen(slug, branch, at, channel);
      } catch (e) {
        debugPrint('The cart’s restaurant could not be read: $e');
        r = _kitchenNamed(c, path);
      }
      if (session != _session) return;
      if (!restaurants.any((x) => x.id == r!.id)) {
        final kitchen = r;
        otherRestaurants = [kitchen];
        menu = [...menu.where((m) => m.restaurantId != kitchen.id), ...items];
      }
    }
    final keep = cartRestaurant?.branchPath == path;
    if (!keep) _emptyCart();
    cartRestaurant = r;
    mode = channel;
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
      _ when e.status == 404 => 'That is no longer on the menu',
      _ => e.message,
    };
  }

  void setCutlery(bool v) {
    cutlery = v;
    notifyListeners();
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

  /// Puts a past order's dishes back in the cart, replacing what is there.
  void reorder(Order o) {
    _emptyCart();
    cartRestaurant = o.restaurant;
    mode = o.mode;
    cart.addAll(o.lines.where((l) => l.item.available).map((l) => l.copy()));
    if (cart.isEmpty) cartRestaurant = null;
    notifyListeners();
    _saveCart();
  }

  // ───────────────────────── Wallet and points
  int wallet = 0;
  final walletTx = <WalletTx>[];
  int points = 0;
  final pointsTx = <WalletTx>[];

  void topUp(int amount, PayMethod via) {
    wallet += amount;
    walletTx.insert(0, WalletTx('Top up', via.label, amount, DateTime.now()));
    _notify(
      'Wallet topped up',
      '${mk(amount)} added from ${via.label}',
      Icons.account_balance_wallet_outlined,
    );
    notifyListeners();
  }

  String? redeemPoints() {
    if (points < 500) return 'You need 500 points. You have $points';
    points -= 500;
    wallet += 2500;
    pointsTx.insert(
      0,
      WalletTx('Redeemed', 'MK 2,500 wallet credit', -500, DateTime.now()),
    );
    walletTx.insert(
      0,
      WalletTx('Points redeemed', '500 points', 2500, DateTime.now()),
    );
    notifyListeners();
    return null;
  }

  // ───────────────────────── Orders
  final orders = <Order>[];

  List<Order> get activeOrders => orders.where((o) => o.status.active).toList();
  List<Order> get pastOrders => orders.where((o) => !o.status.active).toList();
  Order orderById(String id) => orders.firstWhere((o) => o.id == id);

  PlaceResult placeOrder({
    required Fulfilment mode,
    required PayMethod pay,
    DateTime? scheduledFor,
    String repeat = 'Once',
    bool useWallet = false,
    String riderNote = '',
  }) {
    final r = cartRestaurant;
    if (r == null || cart.isEmpty) {
      return const PlaceResult(error: 'Your cart is empty');
    }
    if (!signedIn) {
      return const PlaceResult(error: 'Sign in to place your order');
    }
    if (subtotal < minOrder) {
      return PlaceResult(
        error: 'The minimum order at ${r.name} is ${mk(minOrder)}',
      );
    }
    if (mode == Fulfilment.delivery && address == null) {
      return const PlaceResult(error: 'Add a delivery address first');
    }
    if (mode == Fulfilment.delivery && !delivers) {
      return PlaceResult(error: '${r.name} doesn’t deliver to this address');
    }
    if (!r.open && scheduledFor == null) {
      return PlaceResult(
        error:
            '${r.name} is closed now. Schedule the order for after ${r.opens}',
      );
    }
    final t = total(mode);
    var walletUsed = 0;
    if (pay == PayMethod.wallet) {
      if (wallet < t) {
        return PlaceResult(
          error: 'Your wallet has ${mk(wallet)}. Top up or pay another way',
        );
      }
      walletUsed = t;
    } else if (useWallet) {
      walletUsed = min(wallet, t);
    }

    final now = DateTime.now();
    final o = Order(
      id: 'SW-${48213 + orders.length * 7 + _rnd.nextInt(6)}',
      restaurant: r,
      lines: cart.map((l) => l.copy()).toList(),
      mode: mode,
      address: mode == Fulfilment.delivery ? address : null,
      pay: pay,
      subtotal: subtotal,
      deliveryFee: deliveryFee(mode),
      discount: discount(mode),
      walletUsed: walletUsed,
      placedAt: now,
      handoverCode: '${1000 + _rnd.nextInt(9000)}',
      couponCode: discount(mode) > 0 ? coupon?.code : null,
      scheduledFor: scheduledFor,
      repeat: repeat,
      riderNote: riderNote,
      kitchenNote: kitchenNote,
      cutlery: cutlery,
    );
    o.events.add(OrderEvent(OrderStatus.placed, now));
    if (walletUsed > 0) {
      wallet -= walletUsed;
      walletTx.insert(0, WalletTx('Order ${o.id}', r.name, -walletUsed, now));
    }
    orders.insert(0, o);
    clearCart();
    _notify(
      'Order placed',
      '${r.name} has your order ${o.id}',
      Icons.receipt_long_outlined,
      orderId: o.id,
    );
    notifyListeners();
    return PlaceResult(order: o);
  }

  /// Returns an error message, or null when cancelled and refunded.
  String? cancelOrder(Order o, String reason) {
    if (!o.status.cancellable) {
      return 'The kitchen has started cooking, so this order can no longer be cancelled. Contact support and we will help';
    }
    o.status = OrderStatus.cancelled;
    o.cancelReason = reason;
    o.events.add(OrderEvent(OrderStatus.cancelled, DateTime.now()));
    final paidOnline = o.pay == PayMethod.cash ? 0 : o.dueOnMethod;
    o.refunded = o.walletUsed + paidOnline;
    if (o.refunded > 0) {
      wallet += o.refunded;
      walletTx.insert(
        0,
        WalletTx(
          'Refund ${o.id}',
          'Cancelled order',
          o.refunded,
          DateTime.now(),
        ),
      );
    }
    _notify(
      'Order cancelled',
      o.refunded > 0
          ? '${mk(o.refunded)} is back in your DumaBuy wallet'
          : 'Nothing was charged',
      Icons.cancel_outlined,
      orderId: o.id,
    );
    notifyListeners();
    return null;
  }

  /// The rider (or counter) scans the customer's code. Wrong codes fail.
  bool confirmHandover(Order o, String code) {
    if (code != o.handoverCode || !o.awaitingHandover) return false;
    o.riderProgress = 1;
    _advance(o, OrderStatus.delivered);
    notifyListeners();
    return true;
  }

  void rate(
    Order o, {
    required int food,
    int? rider,
    List<String> tags = const [],
    String text = '',
  }) {
    o.foodRating = food;
    o.riderRating = rider;
    points += 20;
    pointsTx.insert(
      0,
      WalletTx('Review bonus', o.restaurant.name, 20, DateTime.now()),
    );
    notifyListeners();
  }

  // ───────────────────────── Order simulation
  void _tick() {
    final now = DateTime.now();
    var changed = false;
    for (final o in orders) {
      if (!o.status.active) continue;
      final secs = now.difference(o.stageStarted).inMilliseconds / 1000;
      switch (o.status) {
        case OrderStatus.placed:
          if (secs >= 6) {
            _advance(o, OrderStatus.confirmed);
            changed = true;
          }
        case OrderStatus.confirmed:
          final start = o.scheduledFor?.subtract(const Duration(minutes: 30));
          if (start == null ? secs >= 6 : now.isAfter(start)) {
            _advance(o, OrderStatus.preparing);
            changed = true;
          }
        case OrderStatus.preparing:
          if (o.isDelivery && o.rider == null && secs >= 5) {
            o.rider = riders[_rnd.nextInt(riders.length)];
            _notify(
              'Rider assigned',
              '${o.rider!.first} will collect your order from ${o.restaurant.name}',
              Icons.two_wheeler_outlined,
              orderId: o.id,
            );
            changed = true;
          }
          if (secs >= 14) {
            _advance(o, OrderStatus.ready);
            changed = true;
          }
        case OrderStatus.ready:
          if (o.isDelivery && secs >= 6) {
            _advance(o, OrderStatus.onTheWay);
            changed = true;
          }
        case OrderStatus.onTheWay:
          o.riderProgress = (secs / 24).clamp(0, 1);
          changed = true;
          if (secs >= 24) _advance(o, OrderStatus.arrived);
        case OrderStatus.arrived:
        case OrderStatus.delivered:
        case OrderStatus.cancelled:
          break;
      }
    }
    if (changed) notifyListeners();
  }

  void _advance(Order o, OrderStatus s) {
    final now = DateTime.now();
    o.status = s;
    o.stageStarted = now;
    o.events.add(OrderEvent(s, now));
    final r = o.restaurant.name;
    switch (s) {
      case OrderStatus.confirmed:
        _notify(
          'Order accepted',
          '$r accepted ${o.id}',
          Icons.check_circle_outline,
          orderId: o.id,
        );
      case OrderStatus.preparing:
        _notify(
          'Cooking started',
          '$r is making your food',
          Icons.soup_kitchen_outlined,
          orderId: o.id,
        );
      case OrderStatus.ready:
        if (!o.isDelivery) {
          _notify(
            'Ready for pickup',
            'Show your code at the counter at $r',
            Icons.storefront_outlined,
            orderId: o.id,
          );
        }
      case OrderStatus.onTheWay:
        _notify(
          'On the way',
          '${o.riderFirst} picked up your order',
          Icons.two_wheeler_outlined,
          orderId: o.id,
        );
      case OrderStatus.arrived:
        _notify(
          '${o.riderFirst} is outside',
          'Have your delivery code ready',
          Icons.qr_code_2_rounded,
          orderId: o.id,
        );
      case OrderStatus.delivered:
        final earned = o.total ~/ 100;
        points += earned;
        pointsTx.insert(0, WalletTx('Order ${o.id}', r, earned, now));
        _notify(
          o.isDelivery ? 'Delivered' : 'Collected',
          'Enjoy your food. You earned $earned points',
          Icons.done_all_rounded,
          orderId: o.id,
        );
      case OrderStatus.placed:
      case OrderStatus.cancelled:
        break;
    }
  }

  // ───────────────────────── Notifications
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

  void _notify(String title, String body, IconData icon, {String? orderId}) {
    notifications.insert(
      0,
      AppNotification(
        title: title,
        body: body,
        at: DateTime.now(),
        icon: icon,
        orderId: orderId,
      ),
    );
  }

  // ───────────────────────── Chat
  final _threads = <String, List<ChatMessage>>{};
  final typing = <String>{};

  List<ChatMessage> thread(String id) =>
      _threads.putIfAbsent(id, () => _opening(id));

  List<ChatMessage> _opening(String id) {
    final at = DateTime.now();
    if (id.startsWith('rider:')) {
      final o = orderById(id.substring(6));
      return [
        ChatMessage(
          'Hi, this is ${o.riderFirst}. I\'m collecting your order from ${o.restaurant.name}.',
          mine: false,
          at: at,
        ),
      ];
    }
    if (id.startsWith('kitchen:')) {
      final o = orderById(id.substring(8));
      return [
        ChatMessage(
          'Hello from ${o.restaurant.name}. How can we help with your order?',
          mine: false,
          at: at,
        ),
      ];
    }
    if (id.startsWith('ticket:')) return [];
    return [
      ChatMessage(
        '${signedIn ? 'Hi ${name.split(' ').first}' : 'Hi'}, you\'re chatting with DumaBuy support. What can we help with?',
        mine: false,
        at: at,
      ),
    ];
  }

  void send(String threadId, String text) {
    final v = text.trim();
    if (v.isEmpty) return;
    thread(threadId).add(ChatMessage(v, mine: true));
    typing.add(threadId);
    notifyListeners();
    _later(const Duration(milliseconds: 1800), () {
      typing.remove(threadId);
      thread(threadId).add(ChatMessage(_reply(threadId), mine: false));
      notifyListeners();
    });
  }

  String _reply(String id) {
    if (id.startsWith('rider:')) {
      const r = [
        'Okay, noted.',
        'I\'m about 5 minutes away.',
        'Sure, I\'ll call when I\'m at the gate.',
      ];
      return r[_rnd.nextInt(r.length)];
    }
    if (id.startsWith('kitchen:')) {
      return 'Thanks, we\'ve passed that to the kitchen.';
    }
    return 'Thanks for the details. An agent is looking into it now and will reply here.';
  }

  // ───────────────────────── Support tickets
  final tickets = <Ticket>[];

  Ticket report(
    Order o, {
    required String topic,
    required List<CartLine> items,
    required String details,
    required String resolution,
  }) {
    final t = Ticket(
      id: 'T-${1043 + tickets.length}',
      orderId: o.id,
      topic: topic,
      details: details,
      items: items,
      resolution: resolution,
      at: DateTime.now(),
    );
    tickets.insert(0, t);
    o.reported = true;
    final thread = this.thread('ticket:${t.id}');
    thread.add(ChatMessage('$topic on ${o.id}. $details', mine: true));
    thread.add(
      ChatMessage(
        'Thanks, we\'ve opened ticket ${t.id}. An agent will look at it within 15 minutes.',
        mine: false,
      ),
    );
    notifyListeners();

    _later(const Duration(seconds: 15), () {
      t.status = TicketStatus.reviewing;
      thread.add(
        ChatMessage(
          'I\'m checking this with ${o.restaurant.name} now.',
          mine: false,
        ),
      );
      notifyListeners();
    });
    _later(const Duration(seconds: 35), () {
      t.status = TicketStatus.resolved;
      final amount = items.fold(0, (a, l) => a + l.total);
      if (resolution == 'Refund to my wallet' && amount > 0) {
        wallet += amount;
        walletTx.insert(
          0,
          WalletTx('Refund ${o.id}', topic, amount, DateTime.now()),
        );
        t.outcome = '${mk(amount)} refunded to your wallet';
      } else {
        t.outcome = 'Shared with ${o.restaurant.name}';
      }
      thread.add(
        ChatMessage('Sorted. ${t.outcome}. Sorry about this.', mine: false),
      );
      _notify(
        'Ticket ${t.id} resolved',
        t.outcome!,
        Icons.support_agent_outlined,
        orderId: o.id,
      );
      notifyListeners();
    });
    return t;
  }

  void _later(Duration d, VoidCallback fn) => _timers.add(Timer(d, fn));

  @override
  void dispose() {
    _ticker.cancel();
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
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
