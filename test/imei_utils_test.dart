import 'package:flutter_test/flutter_test.dart';
import 'package:emi_locker_dpc/utils/imei_utils.dart';

void main() {
  group('normalizeImei — required cases (Bug 6)', () {
    test('label prefix', () {
      expect(normalizeImei('IMEI1:865076082831375'), '865076082831375');
    });

    test('both labels → IMEI1 and IMEI2', () {
      const raw = 'IMEI1:865076082831375 IMEI2:865076082831367';
      expect(normalizeImei(raw), '865076082831375');
      final pair = parseImeiPair(raw);
      expect(pair.imei1, '865076082831375');
      expect(pair.imei2, '865076082831367');
    });

    test('lower-case spaced label "imei 1 :"', () {
      expect(normalizeImei('imei 1 : 865076082831375'), '865076082831375');
    });

    test('leading space', () {
      expect(normalizeImei(' 355463923573118'), '355463923573118');
    });

    test('trailing space', () {
      expect(normalizeImei('861059088208818 '), '861059088208818');
    });

    test('stray trailing letter', () {
      expect(normalizeImei('865796049659599I'), '865796049659599');
    });

    test('12 digits → null', () {
      expect(normalizeImei('351441686597'), isNull);
    });

    test('18 digits → null', () {
      expect(normalizeImei('350133667678548050'), isNull);
    });

    test('typo failing Luhn → null', () {
      expect(normalizeImei('861614084160538'), isNull);
    });

    test('real IMEI passing Luhn', () {
      expect(normalizeImei('861613084160538'), '861613084160538');
    });

    test('empty and non-numeric → null', () {
      expect(normalizeImei(''), isNull);
      expect(normalizeImei('abc'), isNull);
      expect(normalizeImei(null), isNull);
    });
  });

  group('extra label formats', () {
    test('newline separated, upper case, "IMEI 2"', () {
      final pair = parseImeiPair('IMEI 1: 865076082831375\nIMEI 2: 865076082831367');
      expect(pair.imei1, '865076082831375');
      expect(pair.imei2, '865076082831367');
    });

    test('no spaces between labels', () {
      final pair = parseImeiPair('IMEI1:865076082831375IMEI2:865076082831367');
      expect(pair.imei1, '865076082831375');
      expect(pair.imei2, '865076082831367');
    });

    test('unnumbered label is IMEI 1', () {
      expect(normalizeImei('IMEI: 865076082831375'), '865076082831375');
    });

    test('IMEI2 label only still yields a value', () {
      expect(normalizeImei('IMEI2:865076082831367'), '865076082831367');
      expect(parseImeiPair('IMEI2:865076082831367').imei1, isNull);
      expect(parseImeiPair('IMEI2:865076082831367').imei2, '865076082831367');
    });

    test('unlabeled pair parse puts value in imei1', () {
      final pair = parseImeiPair(' 355463923573118');
      expect(pair.imei1, '355463923573118');
      expect(pair.imei2, isNull);
    });
  });

  group('extractImeiDigits (input formatter helper)', () {
    test('pasted label is not merged into the digits', () {
      expect(extractImeiDigits('IMEI1:865076082831375'), '865076082831375');
    });

    test('slot 2 picks the IMEI2 segment', () {
      expect(
          extractImeiDigits('IMEI1:865076082831375 IMEI2:865076082831367',
              slot: 2),
          '865076082831367');
    });

    test('caps at 15 digits', () {
      expect(extractImeiDigits('350133667678548050'), '350133667678548');
    });
  });

  group('isValidImei', () {
    test('rejects non-digits and wrong length', () {
      expect(isValidImei('86161308416053a'), isFalse);
      expect(isValidImei('86161308416053'), isFalse);
      expect(isValidImei(null), isFalse);
    });
  });
}
