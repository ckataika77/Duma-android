import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/format.dart';
import 'catalog.dart' show Json, kwachaFromApi;
import 'models.dart';

/// Where an order is, named as the API names it.
enum OrderStatus {
  awaitingPayment('awaiting_payment'),
  pending('pending'),
  accepted('accepted'),
  preparing('preparing'),
  ready('ready'),
  pickedUp('picked_up'),
  delivered('delivered'),
  deliveryFailed('delivery_failed'),
  rejected('rejected'),
  cancelled('cancelled');

  const OrderStatus(this.api);
  final String api;

  static OrderStatus of(Object? name) =>
      values.firstWhere((s) => s.api == name);

  /// Ended without the food reaching the customer.
  bool get failed => index >= deliveryFailed.index;
}

/// A mobile money network that can be paid with.
enum Network {
  airtel('airtel_money', 'Airtel Money'),
  mpamba('tnm_mpamba', 'TNM Mpamba');

  const Network(this.api, this.label);
  final String api;
  final String label;

  static Network of(Object? name) => values.firstWhere((n) => n.api == name);

  /// The network a Malawian number is most likely on: 088 and 089 are TNM's.
  static Network ofPhone(String phone) =>
      RegExp(r'^(\+?265|0)?8').hasMatch(phone.replaceAll(RegExp(r'[\s-]'), ''))
      ? mpamba
      : airtel;
}

class OrderEvent {
  const OrderEvent(this.status, this.at, [this.reason]);
  final OrderStatus status;
  final DateTime at;

  /// What was written when it was turned down or cancelled.
  final String? reason;
}

class OrderedLine {
  const OrderedLine(this.json, this.name, this.detail, this.qty, this.total);

  /// The line as the API sent it, to order it again.
  final Json json;
  final String name;
  final String detail;
  final int qty;
  final int total;
}

/// One try at paying for an order.
class Charge {
  const Charge(this.status, this.network, this.last4);

  /// `processing`, `failed`, `paid`, `to_be_refunded` or `under_review`.
  final String status;
  final Network network;
  final String last4;
}

class Refund {
  const Refund(this.amount, {required this.sent});
  final int amount;
  final bool sent;
}

/// The mobile money payment of an order.
class Payment {
  const Payment({
    required this.status,
    required this.amount,
    required this.expiresAt,
    required this.canPay,
    required this.charges,
    required this.refunds,
  });

  factory Payment.fromApi(Json j) => Payment(
    status: j['status'] as String,
    amount: kwachaFromApi(j['amount_minor'])!,
    expiresAt: DateTime.parse(j['expires_at'] as String),
    canPay: j['can_pay'] as bool,
    charges: [
      for (final c in (j['charges'] as List).cast<Json>())
        Charge(
          c['status'] as String,
          Network.of(c['network']),
          c['phone_last4'] as String,
        ),
    ],
    refunds: [
      for (final r in (j['refunds'] as List).cast<Json>())
        Refund(kwachaFromApi(r['amount_minor'])!, sent: r['status'] == 'paid'),
    ],
  );

  /// `pending`, `verifying`, `paid` or `closed`.
  final String status;
  final int amount;
  final DateTime expiresAt;
  final bool canPay;
  final List<Charge> charges;
  final List<Refund> refunds;

  Charge? get last => charges.lastOrNull;

  /// Money that came too late to be used and is returned.
  bool get comesBack =>
      const {'to_be_refunded', 'under_review'}.contains(last?.status);
}

/// What only the order's own page needs.
class OrderDetail {
  const OrderDetail({
    required this.online,
    required this.subtotal,
    required this.deliveryFee,
    required this.lines,
    required this.events,
    required this.note,
    required this.phone,
    required this.address,
    required this.at,
    required this.instructions,
    required this.byCustomer,
    required this.failure,
    required this.payment,
  });

  factory OrderDetail.fromApi(Json j) {
    final to = j['delivery'] as Json?;
    final lat = to?['latitude'] as num?, lng = to?['longitude'] as num?;
    final payment = j['payment'] as Json?;
    return OrderDetail(
      online: j['payment_method'] == 'online',
      subtotal: kwachaFromApi(j['subtotal_minor'])!,
      deliveryFee: kwachaFromApi(j['delivery_fee_minor'])!,
      lines: [
        for (final l in (j['lines'] as List).cast<Json>())
          OrderedLine(
            l,
            l['item']['name'] as String,
            [
              l['variant']['name'] as String,
              for (final g in (l['modifiers'] as List).cast<Json>())
                for (final o in (g['options'] as List).cast<Json>())
                  o['name'] as String,
              ?l['instructions'] as String?,
            ].where((t) => t.isNotEmpty).join(' · '),
            l['quantity'] as int,
            kwachaFromApi(l['line_total_minor'])!,
          ),
      ],
      events: [
        for (final e in (j['events'] as List).cast<Json>())
          OrderEvent(
            OrderStatus.of(e['status']),
            DateTime.parse(e['occurred_at'] as String),
            e['reason'] as String?,
          ),
      ],
      note: j['note'] as String? ?? '',
      phone: (j['contact'] as Json?)?['phone'] as String? ?? '',
      // The API clears personal details some time after the order.
      address: {
        for (final part in ['address_line', 'area', 'city'])
          ?to?[part] as String?,
      }.join(', '),
      at: lat == null || lng == null
          ? null
          : LatLng(lat.toDouble(), lng.toDouble()),
      instructions: to?['instructions'] as String? ?? '',
      byCustomer: j['cancelled_by'] == 'customer',
      failure: j['delivery_failure_code'] as String? ?? '',
      payment: payment == null ? null : Payment.fromApi(payment),
    );
  }

  final bool online;
  final int subtotal;
  final int deliveryFee;
  final List<OrderedLine> lines;
  final List<OrderEvent> events;
  final String note;
  final String phone;
  final String address;
  final LatLng? at;
  final String instructions;
  final bool byCustomer;
  final String failure;
  final Payment? payment;

  /// When it first got to [s], or null.
  DateTime? timeOf(OrderStatus s) =>
      events.where((e) => e.status == s).firstOrNull?.at;

  String? get reason =>
      events.where((e) => e.reason != null).lastOrNull?.reason;
}

/// An order as the list gives it, with its [detail] once that was read.
class Order {
  const Order({
    required this.reference,
    required this.code,
    required this.status,
    required this.mode,
    required this.slug,
    required this.restaurant,
    required this.branchId,
    required this.branch,
    required this.total,
    required this.itemCount,
    required this.placedAt,
    this.scheduledFor,
    this.detail,
  });

  factory Order.fromApi(Json j) {
    final detail = j['lines'] == null ? null : OrderDetail.fromApi(j);
    return Order(
      reference: j['reference'] as String,
      code: j['display_code'] as String,
      status: OrderStatus.of(j['status']),
      mode: Fulfilment.values.byName(j['channel'] as String),
      slug: j['restaurant']['slug'] as String,
      restaurant: j['restaurant']['name'] as String,
      branchId: j['branch']['id'] as int,
      branch: j['branch']['name'] as String,
      total: kwachaFromApi(j['total_minor'])!,
      itemCount:
          j['item_count'] as int? ??
          detail!.lines.fold<int>(0, (sum, l) => sum + l.qty),
      placedAt: DateTime.parse(j['placed_at'] as String),
      scheduledFor: timeFromApi(j['schedule']),
      detail: detail,
    );
  }

  /// The API's name for it, used in every request.
  final String reference;

  /// The short name the restaurant calls out.
  final String code;
  final OrderStatus status;
  final Fulfilment mode;
  final String slug;
  final String restaurant;
  final int branchId;
  final String branch;
  final int total;
  final int itemCount;
  final DateTime placedAt;
  final DateTime? scheduledFor;
  final OrderDetail? detail;

  /// The same order as a newer list has it, keeping what was read of it until
  /// it moves on.
  Order withDetailOf(Order old) =>
      detail != null || old.detail == null || old.status != status
      ? this
      : Order(
          reference: reference,
          code: code,
          status: status,
          mode: mode,
          slug: slug,
          restaurant: restaurant,
          branchId: branchId,
          branch: branch,
          total: total,
          itemCount: itemCount,
          placedAt: placedAt,
          scheduledFor: scheduledFor,
          detail: old.detail,
        );

  bool get isDelivery => mode == Fulfilment.delivery;

  /// Whether anything can still happen to it. A pickup order is over once it
  /// is collected; a delivery that was picked up is on its way.
  bool get active =>
      status.index < OrderStatus.pickedUp.index ||
      (status == OrderStatus.pickedUp && isDelivery);

  bool get cancellable =>
      status == OrderStatus.awaitingPayment || status == OrderStatus.pending;

  /// Money that is on its way back.
  bool get refundOwed => detail?.payment?.refunds.any((r) => !r.sent) ?? false;

  /// The restaurant decides what comes back after these, and may give
  /// nothing, which can be questioned once.
  bool get disputable =>
      status == OrderStatus.deliveryFailed &&
      detail?.payment != null &&
      detail!.payment!.refunds.isEmpty &&
      const {
        'customer_unreachable',
        'customer_refused',
      }.contains(detail!.failure);

  String get headline => switch (status) {
    OrderStatus.awaitingPayment => 'Waiting for your payment',
    OrderStatus.pending => 'Waiting for $restaurant to accept',
    OrderStatus.accepted => 'Accepted by $restaurant',
    OrderStatus.preparing => 'The kitchen is cooking',
    OrderStatus.ready =>
      isDelivery ? 'Packed and ready to leave' : 'Ready to collect',
    OrderStatus.pickedUp => isDelivery ? 'On its way to you' : 'Collected',
    OrderStatus.delivered => 'Delivered',
    OrderStatus.deliveryFailed => 'Couldn’t be delivered',
    OrderStatus.rejected => '$restaurant couldn’t take it',
    OrderStatus.cancelled => 'Cancelled',
  };

  String get shortStatus => stepLabel(status);

  String stepLabel(OrderStatus s) => switch (s) {
    OrderStatus.awaitingPayment => 'Waiting for payment',
    OrderStatus.pending => 'Awaiting kitchen',
    OrderStatus.accepted => 'Accepted',
    OrderStatus.preparing => 'Cooking',
    OrderStatus.ready => isDelivery ? 'Packed' : 'Ready',
    OrderStatus.pickedUp => isDelivery ? 'On the way' : 'Collected',
    OrderStatus.delivered => 'Delivered',
    OrderStatus.deliveryFailed => 'Not delivered',
    OrderStatus.rejected => 'Not accepted',
    OrderStatus.cancelled => 'Cancelled',
  };

  /// The steps to the food. One that ended early shows how far it came.
  List<OrderStatus> get steps {
    final all = [
      if (status == OrderStatus.awaitingPayment || (detail?.online ?? false))
        OrderStatus.awaitingPayment,
      OrderStatus.pending,
      OrderStatus.accepted,
      OrderStatus.preparing,
      OrderStatus.ready,
      OrderStatus.pickedUp,
      if (isDelivery) OrderStatus.delivered,
    ];
    return status.failed
        ? [
            for (final s in all)
              if (detail?.timeOf(s) != null) s,
            status,
          ]
        : all;
  }

  /// 0 to 1, how far along the steps it is.
  double get progress {
    final i = steps.indexOf(status);
    return i <= 0 ? 0 : i / (steps.length - 1);
  }

  /// "for tomorrow, 12:30", or when it was placed.
  String get when => scheduledFor == null
      ? timeLabel(placedAt)
      : 'for ${timeLabel(scheduledFor!)}';
}

/// The time in a `{scheduled_for}` from the API, or null for as soon as
/// possible.
DateTime? timeFromApi(Object? schedule) => schedule == null
    ? null
    : DateTime.parse((schedule as Json)['scheduled_for'] as String);

/// A time the way the API takes it, e.g. `2026-12-24T10:30:00Z`.
String? timeToApi(DateTime? t) =>
    t == null ? null : '${t.toUtc().toIso8601String().substring(0, 19)}Z';
