import 'package:flutter/material.dart';

/// What a dish looks like when drawn. Shared with the customer app's art.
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

enum Vehicle { bicycle, motorbike, car }

extension VehicleX on Vehicle {
  String get label => switch (this) {
    Vehicle.bicycle => 'Bicycle',
    Vehicle.motorbike => 'Motorbike',
    Vehicle.car => 'Car',
  };
  IconData get icon => switch (this) {
    Vehicle.bicycle => Icons.pedal_bike_rounded,
    Vehicle.motorbike => Icons.two_wheeler_rounded,
    Vehicle.car => Icons.directions_car_outlined,
  };
}

enum Payout { airtel, mpamba }

extension PayoutX on Payout {
  String get label => switch (this) {
    Payout.airtel => 'Airtel Money',
    Payout.mpamba => 'TNM Mpamba',
  };
}

/// Where the application to ride stands.
enum Application { none, pending, approved }

/// The stages of one delivery, in order.
enum JobStage {
  toRestaurant,
  atRestaurant,
  toCustomer,
  atCustomer,
  delivered,
  cancelled,
}

extension JobStageX on JobStage {
  bool get active => index <= JobStage.atCustomer.index;
  bool get beforePickup => index <= JobStage.atRestaurant.index;
  String get label => switch (this) {
    JobStage.toRestaurant => 'Heading to the restaurant',
    JobStage.atRestaurant => 'At the restaurant',
    JobStage.toCustomer => 'On the way to the customer',
    JobStage.atCustomer => 'At the customer',
    JobStage.delivered => 'Delivered',
    JobStage.cancelled => 'Cancelled',
  };
}

class JobItem {
  const JobItem(this.name, this.qty, this.kind, [this.detail]);
  final String name;
  final int qty;
  final DishKind kind;
  final String? detail;
}

class Place {
  const Place(this.name, this.area, this.address, {this.note});
  final String name;
  final String area;
  final String address;
  final String? note;
}

class Job {
  Job({
    required this.id,
    required this.restaurant,
    required this.customer,
    required this.items,
    required this.orderTotal,
    required this.cash,
    required this.pickupKm,
    required this.dropKm,
    required this.basePay,
    required this.distancePay,
    required this.code,
    required this.kitchenWait,
    this.tip = 0,
    DateTime? offeredAt,
    this.stage = JobStage.toRestaurant,
  }) : offeredAt = offeredAt ?? DateTime.now();

  final String id;
  final Place restaurant;
  final Place customer;
  final List<JobItem> items;
  final int orderTotal;
  final bool cash;
  final double pickupKm;
  final double dropKm;
  final int basePay;
  final int distancePay;
  int tip;

  /// The customer's 4-digit handover code.
  final String code;

  /// Seconds after the rider arrives before the kitchen marks it ready.
  int kitchenWait;
  final DateTime offeredAt;

  JobStage stage;
  double travel = 0;
  bool kitchenReady = false;
  final Set<int> checked = {};

  /// The rider confirmed the bag is closed and sits upright in the box.
  bool sealed = false;
  bool cashCollected = false;
  bool verified = false;
  DateTime? waitingSince;
  String? cancelReason;
  String? problem;
  int? customerRating;
  final Map<JobStage, DateTime> times = {};

  int get pay => basePay + distancePay + tip;
  int get itemCount => items.fold(0, (a, i) => a + i.qty);
  double get km => pickupKm + dropKm;
  bool get allChecked => checked.length == items.length;
  bool get readyToLeave => allChecked && sealed;
  bool get arrivedWhereHeading => travel >= 1;
  DateTime get finishedAt =>
      times[JobStage.delivered] ?? times[JobStage.cancelled] ?? offeredAt;
  Duration get took => finishedAt.difference(offeredAt);
  String get dropShort => '${customer.area} · ${dropKm.toStringAsFixed(1)} km';
}

enum TxKind { earning, tip, payout, deposit, bonus }

class LedgerTx {
  LedgerTx(this.kind, this.title, this.detail, this.amount, this.at);
  final TxKind kind;
  final String title;
  final String detail;
  final int amount;
  final DateTime at;
}

class Notice {
  Notice(this.title, this.body, this.icon, {DateTime? at, this.jobId})
    : at = at ?? DateTime.now();
  final String title;
  final String body;
  final IconData icon;
  final DateTime at;
  final String? jobId;
  bool read = false;
}

class ChatMessage {
  ChatMessage(this.text, {required this.mine, DateTime? at})
    : at = at ?? DateTime.now();
  final String text;
  final bool mine;
  final DateTime at;
}

enum DocStatus { verified, expiring, missing }

class RiderDoc {
  RiderDoc(this.name, this.status, {this.expires});
  final String name;
  DocStatus status;
  DateTime? expires;
}
