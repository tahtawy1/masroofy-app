import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/money/money_formatter.dart';
import 'package:masroofy_app/domain/exceptions/domain_exceptions.dart';

void main() {
  group('MoneyFormatter', () {
    test('parses valid EGP inputs into integer piastres', () {
      expect(MoneyFormatter.parsePiastres('0'), 0);
      expect(MoneyFormatter.parsePiastres('25'), 2500);
      expect(MoneyFormatter.parsePiastres('25.5'), 2550);
      expect(MoneyFormatter.parsePiastres('25.50'), 2550);
      expect(MoneyFormatter.parsePiastres('25.05'), 2505);
      expect(MoneyFormatter.parsePiastres('1,250.75'), 125075);
    });

    test('rejects invalid monetary inputs', () {
      for (final invalid in ['', 'abc', '-10', '25.123', '25.']) {
        expect(
          () => MoneyFormatter.parsePiastres(invalid),
          throwsA(isA<InvalidMoneyInputException>()),
        );
        expect(MoneyFormatter.tryParsePiastres(invalid), isNull);
      }
    });

    test('formats piastres hiding trailing .00', () {
      expect(MoneyFormatter.formatEgp(0), '0 EGP');
      expect(MoneyFormatter.formatEgp(2500), '25 EGP');
      expect(MoneyFormatter.formatEgp(2550), '25.50 EGP');
      expect(MoneyFormatter.formatEgp(2505), '25.05 EGP');
      expect(MoneyFormatter.formatEgp(100000), '1,000 EGP');
      expect(MoneyFormatter.formatEgp(-2550), '-25.50 EGP');
      expect(MoneyFormatter.formatEgp(2500, includeCurrency: false), '25');
    });
  });
}
