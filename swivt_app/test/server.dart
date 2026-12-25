import 'dart:io';

import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/models.dart';
import 'package:swivt_app/data/store.dart';

/// Keeps one cart, the addresses and the orders the way the API does: a version that
/// every change must name, and prices of its own.
class CartServer extends AppStore {
  Json? cartNow;
  final saved = <Json>[];
  final sent = <String>[];
  int _ids = 100;

  /// What the next call fails with.
  Object? failure;

  /// Dishes that are refused.
  final refused = <int>{};
  bool offline = false;

  @override
  Future<Json> account(
    String method,
    String path, [
    Json? body,
    String? key,
  ]) async {
    final at = path.split('?').first;
    sent.add('$method $at');
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (offline) throw const SocketException('offline');
    final fail = failure;
    if (fail != null && method != 'GET') {
      failure = null;
      throw fail;
    }
    if (at.startsWith('me/addresses')) return _addresses(method, at, body);
    if (at.startsWith('me/orders')) return _orders(method, at, body, key);
    if (at == 'checkout') return _checkOut(body!, key!);
    if (method == 'GET') return {'data': _view()};
    final c = cartNow;
    if (body!['version'] != c?['version']) {
      throw const ApiException(409, 'Changed.', 'stale_resource');
    }
    final lines = c?['lines'] as List<Json>? ?? [];
    final id = int.tryParse(at.split('/').last);
    switch ('$method ${at.split('/').take(2).join('/')}') {
      case 'PUT cart':
        final same = c?['branch'] == body['branch_id'];
        final time = body.containsKey('scheduled_for')
            ? body['scheduled_for']
            : same
            ? c!['when']
            : null;
        // Nothing is made in 2098.
        if (body.containsKey('scheduled_for') && '$time'.startsWith('2098')) {
          throw const ApiException(
            422,
            'Not then.',
            'schedule_not_available',
            'too_soon',
          );
        }
        cartNow = {
          'when': time,
          'version': same ? c!['version'] + 1 : 1,
          'branch': body['branch_id'],
          'channel': body['channel'],
          'lines': same ? lines : <Json>[],
        };
        return {'data': _view()};
      case 'DELETE cart':
        cartNow = null;
        return {};
      case 'POST cart/lines':
        if (refused.contains(body['item_id'])) {
          throw const ApiException(422, 'Sold out.', 'selection_not_valid');
        }
        lines.add({...body, 'id': ++_ids});
      case 'PATCH cart/lines':
        lines.firstWhere((l) => l['id'] == id).addAll(body);
      case 'DELETE cart/lines':
        lines.removeWhere((l) => l['id'] == id);
    }
    c!['version'] = c['version'] + 1;
    return {'data': _view()};
  }

  Json _addresses(String method, String path, Json? body) {
    if (method == 'GET') return {'data': saved};
    final id = int.tryParse(
      path.split('/')[2 < path.split('/').length ? 2 : 1],
    );
    if (method == 'DELETE') {
      saved.removeWhere((a) => a['id'] == id);
      return {};
    }
    final a = {...body!, 'id': ++_ids, 'is_default': saved.isEmpty};
    saved.add(a);
    return {'data': a};
  }

  /// What one dish costs, in tambala.
  int price = 450000;

  int get sum => [
    for (final l in cartNow!['lines'] as List<Json>)
      price * (l['quantity'] as int),
  ].fold(0, (a, b) => a + b);

  // ───────────────────────── Orders
  final placed = <Json>[];

  /// The key of every request that carried one.
  final keys = <String>[];
  final _done = <String, Json>{};

  /// Loses the next answer, after doing what was asked.
  bool loseAnswer = false;

  Json _once(String key, Json Function() act) {
    keys.add(key);
    final reply = _done[key] ??= act();
    if (loseAnswer) {
      loseAnswer = false;
      throw const SocketException('no answer');
    }
    return reply;
  }

  Json _checkOut(Json body, String key) => _once(key, () {
    if (body['expected_total_minor'] != sum) {
      throw const ApiException(409, 'Changed.', 'price_changed');
    }
    final online = body['payment_method'] == 'online';
    final o = order(
      reference: 'REF${placed.length + 1}',
      status: online ? 'awaiting_payment' : 'pending',
      channel: body['channel'] as String,
      online: online,
      when: body['scheduled_for'] as String?,
      total: sum,
    );
    o['note'] = body['note'];
    o['contact']['phone'] = body['contact_phone'];
    placed.insert(0, o);
    cartNow = null;
    return {'data': o};
  });

  Json _orders(String method, String at, Json? body, String? key) {
    final parts = at.split('/');
    if (parts.length == 2) {
      return {
        'data': [
          for (final o in placed)
            {...o, 'item_count': 1}
              ..removeWhere((k, _) => k == 'lines' || k == 'payment'),
        ],
        'meta': {'total': placed.length},
      };
    }
    final o = placed.firstWhere(
      (o) => o['reference'] == parts[2],
      orElse: () => throw const ApiException(404, 'Not found.'),
    );
    if (method == 'GET') return {'data': o};
    switch (parts[3]) {
      case 'cancel':
        if (!{'pending', 'awaiting_payment'}.contains(o['status'])) {
          throw const ApiException(
            409,
            'It can’t be cancelled any more.',
            'invalid_order_transition',
          );
        }
        move(o, 'cancelled', reason: body!['reason'] as String?);
        o['cancelled_by'] = 'customer';
      case 'payments':
        return _once(key!, () {
          final p = o['payment'] as Json;
          (p['charges'] as List).add({
            'reference': 'c',
            'status': 'processing',
            'network': body!['network'],
            'phone_last4': '4567',
            'failure_code': null,
          });
          p['can_pay'] = false;
          return {'data': p};
        });
    }
    return {'data': o};
  }

  /// The restaurant, or the clock, moves an order on.
  void move(Json o, String status, {String? reason}) {
    o['status'] = status;
    (o['events'] as List).add({
      'event': status,
      'status': status,
      'actor': 'restaurant',
      'failure_code': null,
      'reason': reason,
      'occurred_at': '2026-12-24T10:30:00Z',
    });
  }

  Json? _view() {
    final c = cartNow;
    return c == null
        ? null
        : {
            'id': 31,
            'version': c['version'],
            'schedule': c['when'] == null ? null : {'scheduled_for': c['when']},
            'channel': c['channel'],
            'restaurant': {'slug': 'new-place', 'name': 'New Place'},
            'branch': {'id': c['branch'], 'name': 'Area 3'},
            'lines': [
              for (final l in c['lines'] as List<Json>)
                {
                  'id': l['id'],
                  'item': {'id': l['item_id'], 'name': 'Dish'},
                  'variant': {'id': l['variant_id'], 'name': 'Size'},
                  'modifiers': [
                    for (final m in l['modifiers'] as List)
                      {
                        'group': {'id': m['group_id'], 'name': 'Sides'},
                        'options': [
                          for (final o in m['option_ids'] as List)
                            {'id': o, 'name': 'Option'},
                        ],
                      },
                  ],
                  'quantity': l['quantity'],
                  'instructions': l['instructions'],
                  'unit_price_minor': price,
                  'line_total_minor': price * (l['quantity'] as int),
                  'refusal': null,
                },
            ],
            'quote': {
              'total_minor': sum,
              'minimum_order_minor': 100000,
              'branch': {'accepting': true, 'reason': null},
              'delivery': null,
            },
          };
  }
}

/// An order the way the API sends one.
Json order({
  String reference = 'REF1',
  String status = 'pending',
  String channel = 'delivery',
  bool online = false,
  String? when,
  int total = 550000,
}) => {
  'reference': reference,
  'display_code': 'A-$reference',
  'status': status,
  'channel': channel,
  'restaurant': {'slug': 'new-place', 'name': 'New Place'},
  'branch': {'id': 4, 'name': 'Area 3'},
  'payment_method': online ? 'online' : 'cash',
  'subtotal_minor': total,
  'delivery_fee_minor': 0,
  'total_minor': total,
  'lines': [
    {
      'line_number': 1,
      'item': {'id': 9, 'name': 'Dish 9'},
      'variant': {'id': 2, 'name': 'Large'},
      'modifiers': [
        {
          'group': {'id': 7, 'name': 'Sides'},
          'options': [
            {'id': 71, 'name': 'Chips', 'price_minor': 50000},
          ],
        },
      ],
      'quantity': 1,
      'unit_price_minor': total,
      'line_total_minor': total,
      'instructions': null,
    },
  ],
  'note': null,
  'contact': <String, dynamic>{'name': 'A', 'display_name': 'A', 'phone': null},
  'delivery': channel == 'pickup'
      ? null
      : {
          'address_line': 'Area 3',
          'area': 'Area 3',
          'city': 'Lilongwe',
          'landmark': null,
          'latitude': null,
          'longitude': null,
          'instructions': null,
        },
  'cancelled_by': null,
  'delivery_failure_code': null,
  'events': <Json>[
    {
      'event': 'placed',
      'status': online ? 'awaiting_payment' : 'pending',
      'actor': 'customer',
      'failure_code': null,
      'reason': null,
      'occurred_at': '2026-12-24T10:00:00Z',
    },
  ],
  'placed_at': '2026-12-24T10:00:00Z',
  'schedule': when == null ? null : {'scheduled_for': when},
  if (online)
    'payment': <String, dynamic>{
      'reference': 'p',
      'status': 'pending',
      'amount_minor': total,
      'expires_at': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 15))
          .toIso8601String(),
      'can_pay': true,
      'charges': <Json>[],
      'refunds': <Json>[],
    },
};

const kitchen = Restaurant(
  id: 'new-place',
  name: 'New Place',
  cuisine: 'Pizza',
  area: 'Area 3',
  about: '',
  etaMin: 20,
  etaMax: 30,
  deliveryFee: 1000,
  minOrder: 1000,
  distanceKm: 1,
  opens: '08:00',
  closes: '20:00',
  kind: DishKind.pizza,
  categoryIds: ['pizza'],
  seed: 1,
  branchPath: 'new-place/branches/4',
);
const chips = Option('Chips', 500, 71);
const large = Option('Large', 1000, 2);
MenuItem dish(int id) => MenuItem(
  id: 'api-$id',
  restaurantId: 'new-place',
  section: 'Plates',
  name: 'Dish $id',
  description: '',
  price: 3000,
  kind: DishKind.pizza,
  seed: id,
  apiId: id,
  variantId: 1,
  sizes: const [Option('Small', 0, 1), large],
  groups: const [
    OptionGroup('Sides', [chips], id: 7, max: 1),
  ],
);
