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

  group('findImeisInText (screenshot OCR / clipboard)', () {
    const a = '865076082831375';
    const b = '865076082831367';

    test('typical *#06# OCR text with labels on their own lines', () {
      expect(findImeisInText('IMEI1\n$a\nIMEI2\n$b\nSN\nR58N12ABCDE'), [a, b]);
    });

    test('labels in reverse screen order still map to the right slot', () {
      expect(findImeisInText('IMEI 2: $b\nIMEI 1: $a'), [a, b]);
    });

    test('OCR put all labels first: falls back to screen order', () {
      expect(findImeisInText('IMEI1\nIMEI2\n$a\n$b'), [a, b]);
    });

    test('IMEI (SIM 2) style labels', () {
      expect(findImeisInText('IMEI (SIM 2)\n$b\nIMEI (SIM 1)\n$a'), [a, b]);
    });

    test('grouped digits and dashes are joined', () {
      expect(findImeisInText('IMEI: 86 507608 283137 5'), [a]);
      expect(findImeisInText('86-507608-283137-5'), [a]);
    });

    test('two IMEIs on one line with a single space', () {
      expect(findImeisInText('$a $b'), [a, b]);
    });

    test('drops IMEI SV, serial, MEID, EID and invalid Luhn', () {
      expect(
          findImeisInText('IMEI SV 01\nMEID 35507608283137\n'
              'EID 89049032004008882600012345678901\n865076082831376\n'
              '${a}01'),
          isEmpty);
    });

    test('IMEI with a /SV suffix', () {
      expect(findImeisInText('IMEI1 $a/01'), [a]);
    });

    test('duplicates are removed', () {
      expect(findImeisInText('$a\n$a\n$b'), [a, b]);
    });

    test('copied single value from Settings', () {
      expect(findImeisInText(a), [a]);
      expect(findImeisInText(null), isEmpty);
      expect(findImeisInText('hello'), isEmpty);
    });
  });
}
