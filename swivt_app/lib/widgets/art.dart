import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/models.dart';
import '../theme/theme.dart';

// Food is shown with stock photos until restaurants upload their own
// (assets/food/CREDITS.txt). The map is drawn in code; the hand-over QR is
// a real code from qr_flutter.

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

/// The dish's own photo, or a stock one.
String dishPhoto(MenuItem m) => m.image ?? foodPhoto(m.kind, m.seed);

/// A picture from a link or from the app's assets.
ImageProvider photoFrom(String src) =>
    src.startsWith('http') ? NetworkImage(src) : AssetImage(src);

/// A food photo: [image] when there is one, else (or if it won't load) a stock
/// photo for the dish kind. [seed] picks among the photos of that kind.
class PlateArt extends StatelessWidget {
  const PlateArt({
    super.key,
    required this.kind,
    this.seed = 0,
    this.height,
    this.width,
    this.radius = 0,
    this.dim = false,
    this.image,
  });

  final String? image;
  final DishKind kind;
  final int seed;
  final double? height;
  final double? width;
  final double radius;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final stock = foodPhoto(kind, seed);
    Widget picture(String src, ImageErrorWidgetBuilder onError) => Image(
      image: ResizeImage(photoFrom(src), width: 900),
      fit: BoxFit.cover,
      height: height,
      width: width ?? double.infinity,
      gaplessPlayback: true,
      // A photo on its way in from the network leaves no bare gap.
      frameBuilder: (_, child, frame, sync) => sync || frame != null
          ? child
          : ColoredBox(color: Sw.surface2, child: child),
      errorBuilder: onError,
    );
    Widget blank(_, _, _) => ColoredBox(color: Sw.surface2);
    Widget img = image == null
        ? picture(stock, blank)
        : picture(image!, (_, _, _) => picture(stock, blank));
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

/// The hand-over QR. A real, scannable code: the rider app reads [data]
/// (`orderId:code`) with the camera. Dark modules on warm white so phone
/// cameras pick it up even at low screen brightness.
const _qrInk = Color(0xFF14110D);

class QrArt extends StatelessWidget {
  const QrArt(this.data, {super.key, this.size = 180});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'QR code',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Sw.warmWhite,
          borderRadius: BorderRadius.circular(18),
          // Sets the white card off a light page.
          border: Border.all(color: Sw.lineStrong),
        ),
        child: QrImageView(
          data: data,
          padding: EdgeInsets.zero,
          backgroundColor: Sw.warmWhite,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          // Always near-black: a scanner needs dark on light, whatever
          // the app's theme.
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: _qrInk,
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: _qrInk,
          ),
        ),
      ),
    );
  }
}
