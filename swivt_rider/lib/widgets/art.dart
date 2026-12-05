import 'dart:math';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/theme.dart';

// Food is shown with stock photos until restaurants upload their own
// (assets/food/CREDITS.txt). The hand-over QR is drawn in code; maps are real (widgets/map.dart).

const _photoCount = {
  DishKind.nsima: 2,
  DishKind.chambo: 2,
  DishKind.grill: 3,
  DishKind.burger: 4,
  DishKind.pizza: 3,
  DishKind.chicken: 3,
  DishKind.curry: 3,
  DishKind.rice: 3,
  DishKind.salad: 3,
  DishKind.bakery: 4,
  DishKind.noodles: 2,
  DishKind.drink: 2,
  DishKind.chips: 2,
};

String foodPhoto(DishKind kind, int seed) =>
    'assets/food/${kind.name}_${seed.abs() % _photoCount[kind]!}.jpg';

/// A food photo for a dish kind. [seed] picks among the photos of that kind.
class PlateArt extends StatelessWidget {
  const PlateArt({
    super.key,
    required this.kind,
    this.seed = 0,
    this.height,
    this.width,
    this.radius = 0,
    this.dim = false,
  });

  final DishKind kind;
  final int seed;
  final double? height;
  final double? width;
  final double radius;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    Widget img = Image.asset(
      foodPhoto(kind, seed),
      fit: BoxFit.cover,
      height: height,
      width: width ?? double.infinity,
      cacheWidth: 900,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => ColoredBox(color: Sw.surface2),
    );
    if (dim) {
      img = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0, 0, 0, 0.5, 0,
        ]),
        child: img,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: width ?? double.infinity,
        child: img,
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── QR

/// A QR-style code for the hand-over. Visual only in this UI build.
class QrArt extends StatelessWidget {
  const QrArt(this.data, {super.key, this.size = 180});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Sw.text,
        borderRadius: BorderRadius.circular(18),
      ),
      child: CustomPaint(painter: _QrPainter(data)),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);
  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 25;
    final cell = size.width / n;
    final ink = Paint()..color = Sw.bg;
    final seed = data.codeUnits.fold(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final r = Random(seed);

    bool inFinder(int x, int y) {
      bool box(int ox, int oy) =>
          x >= ox && x < ox + 8 && y >= oy && y < oy + 8;
      return box(0, 0) || box(n - 8, 0) || box(0, n - 8);
    }

    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (inFinder(x, y)) continue;
        if (r.nextDouble() < 0.48) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                x * cell,
                y * cell,
                cell,
                cell,
              ).deflate(cell * 0.06),
              Radius.circular(cell * 0.25),
            ),
            ink,
          );
        }
      }
    }

    void finder(int ox, int oy) {
      final o = Offset(ox * cell, oy * cell);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          o & Size(cell * 7, cell * 7),
          Radius.circular(cell * 1.6),
        ),
        ink,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (o + Offset(cell, cell)) & Size(cell * 5, cell * 5),
          Radius.circular(cell * 1.1),
        ),
        Paint()..color = Sw.text,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (o + Offset(cell * 2, cell * 2)) & Size(cell * 3, cell * 3),
          Radius.circular(cell * 0.8),
        ),
        ink,
      );
    }

    finder(0, 0);
    finder(n - 7, 0);
    finder(0, n - 7);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
