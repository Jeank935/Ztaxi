import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/map_icons.dart';

const _pngSignature = [0x89, 0x50, 0x4E, 0x47];

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

void main() {
  testWidgets('icons are PNGs drawn at the device pixel ratio', (tester) async {
    await tester.runAsync(() async {
      final icons = await renderMapIcons(devicePixelRatio: 3);
      expect(icons.keys, {taxiIconName, pickupIconName, destinationIconName});
      for (final bytes in icons.values) {
        expect(bytes.sublist(0, 4), _pngSignature);
      }
      final taxi = await _decode(icons[taxiIconName]!);
      expect(taxi.width, (taxiIconSize.width * 3).ceil());
      expect(taxi.height, (taxiIconSize.height * 3).ceil());
      // The taxi is taller than wide: it points north before rotation.
      expect(taxi.height, greaterThan(taxi.width));
    });
  });

  testWidgets('a lower pixel ratio gives smaller images', (tester) async {
    await tester.runAsync(() async {
      final small = await renderMapIcons(devicePixelRatio: 1);
      final pin = await _decode(small[pickupIconName]!);
      expect(pin.width, pinIconSize.width.ceil());
    });
  });
}
