import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

// Map icons drawn in code: no image assets or third-party artwork to license.
// MapLibre Android reads the bitmap at the screen density, so icons are
// rendered at logical size × device pixel ratio.

const taxiIconName = 'ztaxi-taxi';
const pickupIconName = 'ztaxi-pickup';
const destinationIconName = 'ztaxi-destination';

/// Logical (dp) size of the taxi image, including room for its shadow.
const taxiIconSize = Size(40, 64);

/// Logical (dp) size of the pickup and destination pins.
const pinIconSize = Size(30, 30);

const _taxiYellow = Color(0xffffc928);
const _taxiYellowEdge = Color(0xffd99c00);
const _taxiOutline = Color(0xb36b4d00);
const _glassDark = Color(0xff16222b);
const _glassLight = Color(0xff3a4c59);
const _ink = Color(0xff17251f);
const _pickupGreen = Color(0xff1f9d61);
const _shadow = Color(0x73000000);

Future<Map<String, Uint8List>> renderMapIcons({
  required double devicePixelRatio,
}) async => {
  taxiIconName: await _render(taxiIconSize, devicePixelRatio, _paintTaxi),
  pickupIconName: await _render(pinIconSize, devicePixelRatio, _paintPickup),
  destinationIconName: await _render(
    pinIconSize,
    devicePixelRatio,
    _paintDestination,
  ),
};

Future<Uint8List> _render(
  Size logical,
  double scale,
  void Function(Canvas canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  paint(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (logical.width * scale).ceil(),
    (logical.height * scale).ceil(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  if (data == null) throw StateError('Could not encode a map icon.');
  return data.buffer.asUint8List();
}

Paint _blurredShadow(double sigma) =>
    Paint()
      ..color = _shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

/// Top-down taxi pointing north (the map rotates it to the heading).
void _paintTaxi(Canvas canvas) {
  const body = Rect.fromLTWH(9, 9, 22, 46);
  final bodyShape = RRect.fromRectAndRadius(body, const Radius.circular(8));

  canvas.drawRRect(
    bodyShape.shift(const Offset(0, 2.5)).inflate(1.5),
    _blurredShadow(3),
  );

  // Side mirrors.
  final mirror = Paint()..color = _ink;
  for (final x in [7.2, 32.8]) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, 23), width: 3.6, height: 2.6),
      mirror,
    );
  }

  canvas.drawRRect(
    bodyShape,
    Paint()
      ..shader = const LinearGradient(
        colors: [_taxiYellowEdge, _taxiYellow, _taxiYellow, _taxiYellowEdge],
        stops: [0, 0.3, 0.7, 1],
      ).createShader(body),
  );

  final glass =
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_glassLight, _glassDark],
        ).createShader(const Rect.fromLTWH(11, 17, 18, 32));

  // Windshield (front, at the top) and rear window.
  final windshield =
      Path()
        ..moveTo(11.6, 25.5)
        ..lineTo(28.4, 25.5)
        ..lineTo(26.8, 18.2)
        ..quadraticBezierTo(20, 16.4, 13.2, 18.2)
        ..close();
  canvas.drawPath(windshield, glass);
  final rearWindow =
      Path()
        ..moveTo(12.6, 44.5)
        ..lineTo(27.4, 44.5)
        ..lineTo(26.4, 49.6)
        ..quadraticBezierTo(20, 51, 13.6, 49.6)
        ..close();
  canvas.drawPath(rearWindow, glass);

  // Hood creases and a soft side sheen.
  final crease =
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = const Color(0x40000000);
  canvas.drawLine(const Offset(15.5, 11.5), const Offset(14.5, 17.5), crease);
  canvas.drawLine(const Offset(24.5, 11.5), const Offset(25.5, 17.5), crease);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(10.6, 13, 1.6, 36),
      const Radius.circular(0.8),
    ),
    Paint()..color = const Color(0x55ffffff),
  );

  // Roof with a soft edge.
  final roof = RRect.fromRectAndRadius(
    const Rect.fromLTWH(12.4, 26.6, 15.2, 16.8),
    const Radius.circular(3.5),
  );
  canvas.drawRRect(roof, Paint()..color = const Color(0xffffd54f));
  canvas.drawRRect(
    roof,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.4
      ..color = const Color(0x66d99c00),
  );

  // Roof sign.
  final sign = RRect.fromRectAndRadius(
    Rect.fromCenter(center: const Offset(20, 35), width: 11, height: 4.6),
    const Radius.circular(1.4),
  );
  canvas.drawRRect(sign, Paint()..color = _ink);
  canvas.drawRRect(sign.deflate(1), Paint()..color = const Color(0xfffff4c2));

  // Headlights (front) and tail lights (rear).
  final headlight = Paint()..color = const Color(0xfffffbe8);
  final taillight = Paint()..color = const Color(0xffe0393e);
  for (final x in [11.5, 24.5]) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 9.6, 4, 2.2),
        const Radius.circular(1.1),
      ),
      headlight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 52.4, 4, 2),
        const Radius.circular(1),
      ),
      taillight,
    );
  }

  canvas.drawRRect(
    bodyShape,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = _taxiOutline,
  );
}

void _paintPickup(Canvas canvas) {
  const center = Offset(15, 14);
  canvas.drawCircle(center + const Offset(0, 1.5), 11, _blurredShadow(2.5));
  canvas.drawCircle(center, 11, Paint()..color = const Color(0xffffffff));
  canvas.drawCircle(center, 8, Paint()..color = _pickupGreen);
  canvas.drawCircle(center, 3.2, Paint()..color = const Color(0xffffffff));
}

void _paintDestination(Canvas canvas) {
  const center = Offset(15, 14);
  final outer = RRect.fromRectAndRadius(
    Rect.fromCenter(center: center, width: 21, height: 21),
    const Radius.circular(5),
  );
  canvas.drawRRect(outer.shift(const Offset(0, 1.5)), _blurredShadow(2.5));
  canvas.drawRRect(outer, Paint()..color = const Color(0xffffffff));
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 15, height: 15),
      const Radius.circular(3),
    ),
    Paint()..color = _ink,
  );
  canvas.drawRect(
    Rect.fromCenter(center: center, width: 5, height: 5),
    Paint()..color = const Color(0xffffffff),
  );
}
