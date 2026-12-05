import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/auth/ecuador_phone.dart';

void main() {
  group('toEcuadorMobileE164', () {
    test('accepts the national format with a leading zero', () {
      expect(toEcuadorMobileE164('0991234567'), '+593991234567');
    });

    test('accepts the number without the leading zero', () {
      expect(toEcuadorMobileE164('991234567'), '+593991234567');
    });

    test('accepts international formats with spaces and dashes', () {
      expect(toEcuadorMobileE164('+593 99-123-4567'), '+593991234567');
      expect(toEcuadorMobileE164('593 99 123 4567'), '+593991234567');
      expect(toEcuadorMobileE164(' (099) 123 4567 '), '+593991234567');
    });

    test('drops a zero written after the country code', () {
      expect(toEcuadorMobileE164('+593 099 123 4567'), '+593991234567');
    });

    test('rejects landlines, short numbers, letters and other countries', () {
      expect(toEcuadorMobileE164('072605123'), isNull);
      expect(toEcuadorMobileE164('09912345'), isNull);
      expect(toEcuadorMobileE164('099123456789'), isNull);
      expect(toEcuadorMobileE164('09912abc67'), isNull);
      expect(toEcuadorMobileE164('+57 300 123 4567'), isNull);
      expect(toEcuadorMobileE164(''), isNull);
    });
  });

  group('formatEcuadorMobile', () {
    test('shows the number the way people write it in Ecuador', () {
      expect(formatEcuadorMobile('+593990000000'), '099 000 0000');
      expect(formatEcuadorMobile('+593991234567'), '099 123 4567');
    });

    test('leaves other values untouched', () {
      expect(formatEcuadorMobile('+573001234567'), '+573001234567');
      expect(formatEcuadorMobile('+59399'), '+59399');
    });
  });
}
