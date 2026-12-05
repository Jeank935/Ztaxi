import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/driver/driver_application.dart';
import 'package:ztaxi/driver/driver_repository.dart';

final _photo = DriverPhoto(bytes: Uint8List.fromList([1, 2, 3]));

DriverApplication _application({
  String name = 'Ana Pérez',
  String make = 'Chevrolet',
  String year = '2018',
  String plate = 'zab1234',
  String cooperative = 'Cooperativa Zamora',
  String unitNumber = '12',
  DriverPhoto? photo,
  DriverPhoto? licensePhoto,
}) => DriverApplication.create(
  name: name,
  photo: photo,
  make: make,
  model: 'Aveo',
  year: year,
  plate: plate,
  color: 'Amarillo',
  cooperative: cooperative,
  unitNumber: unitNumber,
  licensePhoto: licensePhoto,
  currentYear: 2026,
);

void main() {
  group('normalizePlate', () {
    test('accepts Ecuadorian plates and stores them as ABC-1234', () {
      expect(normalizePlate('zab1234'), 'ZAB-1234');
      expect(normalizePlate(' ZAB-123 '), 'ZAB-123');
      expect(normalizePlate('zab 1234'), 'ZAB-1234');
    });

    test('rejects plates that do not have 3 letters and 3 or 4 digits', () {
      for (final plate in [
        '',
        'ZA-1234',
        'ZABC-1234',
        'ZAB-12',
        'ZAB-12345',
        '123-ZAB',
      ]) {
        expect(normalizePlate(plate), isNull, reason: plate);
      }
    });
  });

  group('DriverValidators', () {
    test('requires a name', () {
      expect(DriverValidators.name('  '), isNotNull);
      expect(DriverValidators.name('Ana'), isNull);
    });

    test('accepts years from 1980 to next year only', () {
      expect(DriverValidators.year('1979', currentYear: 2026), isNotNull);
      expect(DriverValidators.year('1980', currentYear: 2026), isNull);
      expect(DriverValidators.year('2027', currentYear: 2026), isNull);
      expect(DriverValidators.year('2028', currentYear: 2026), isNotNull);
      expect(DriverValidators.year('20a8', currentYear: 2026), isNotNull);
    });

    test('requires the cooperative and the unit number', () {
      expect(
        DriverValidators.cooperative(' '),
        'Escribe el nombre de tu cooperativa.',
      );
      expect(DriverValidators.unitNumber(''), 'Escribe tu número de unidad.');
      expect(DriverValidators.cooperative('Cooperativa Zamora'), isNull);
      expect(DriverValidators.unitNumber('12'), isNull);
    });

    test('rejects texts longer than the server accepts', () {
      expect(DriverValidators.name('a' * 40), isNull);
      expect(DriverValidators.name('a' * 41), 'Usa como máximo 40 caracteres.');
      expect(DriverValidators.cooperative('a' * 61), isNotNull);
      expect(DriverValidators.unitNumber('1' * 11), isNotNull);
      expect(DriverValidators.vehicleText('a' * 31, 'Escribe.'), isNotNull);
    });
  });

  group('DriverApplication.create', () {
    test('normalizes the plate and does not require photos', () {
      final application = _application();
      expect(application.vehicle.plate, 'ZAB-1234');
      expect(application.vehicle.year, 2018);
      expect(application.photo, isNull);
      expect(application.licensePhoto, isNull);
      expect(application.registrationPhoto, isNull);
    });

    test('trims the cooperative data and keeps the photos it gets', () {
      final application = _application(
        cooperative: '  Cooperativa Zamora  ',
        unitNumber: ' 12 ',
        photo: _photo,
        licensePhoto: _photo,
      );
      expect(application.cooperative, 'Cooperativa Zamora');
      expect(application.unitNumber, '12');
      expect(application.photo, same(_photo));
      expect(application.licensePhoto, same(_photo));
    });

    test('rejects invalid required data', () {
      expect(() => _application(name: ''), throwsArgumentError);
      expect(() => _application(year: '1950'), throwsArgumentError);
      expect(() => _application(plate: 'ZAB'), throwsArgumentError);
      expect(() => _application(cooperative: '  '), throwsArgumentError);
      expect(() => _application(unitNumber: ''), throwsArgumentError);
      expect(() => _application(make: 'a' * 31), throwsArgumentError);
    });
  });

  test('the in-memory repository keeps photos and the submission', () async {
    final repository = InMemoryDriverRepository();
    expect(repository.acceptsPhotos, isTrue);
    expect(await repository.hasPendingApplication(), isFalse);
    await repository.submit(_application());
    expect(await repository.hasPendingApplication(), isTrue);
  });
}
