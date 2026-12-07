import '../../domain/exceptions/domain_exceptions.dart';

/// Parses and formats EGP monetary amounts stored as integer piastres (`1 EGP = 100 piastres`).
abstract final class MoneyFormatter {
  static final RegExp _inputPattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

  /// Parses [input] (with up to two decimal places) into integer piastres.
  ///
  /// Throws [InvalidMoneyInputException] if [input] is empty, negative,
  /// non-numeric, or has more than two decimal places.
  static int parsePiastres(String input) {
    final trimmed = input.trim().replaceAll(',', '');
    final match = _inputPattern.firstMatch(trimmed);
    if (match == null) {
      throw const InvalidMoneyInputException();
    }

    final wholePart = int.tryParse(match.group(1)!);
    if (wholePart == null) {
      throw const InvalidMoneyInputException();
    }

    final fractionRaw = match.group(2);
    final fractionPiastres = switch (fractionRaw) {
      null => 0,
      final s when s.length == 1 => int.parse(s) * 10,
      final s => int.parse(s),
    };

    return wholePart * 100 + fractionPiastres;
  }

  /// Parses [input] into integer piastres, returning `null` if invalid.
  static int? tryParsePiastres(String input) {
    try {
      return parsePiastres(input);
    } on InvalidMoneyInputException {
      return null;
    }
  }

  /// Formats integer [piastres] for display, hiding trailing `.00` and keeping
  /// two decimal places when fractional piastres are non-zero.
  static String formatEgp(int piastres, {bool includeCurrency = true}) {
    final isNegative = piastres < 0;
    final absPiastres = piastres.abs();
    final whole = absPiastres ~/ 100;
    final remainder = absPiastres % 100;

    final formattedWhole = _formatThousands(whole);
    final sign = isNegative ? '-' : '';
    final amountText = remainder == 0
        ? '$sign$formattedWhole'
        : '$sign$formattedWhole.${remainder.toString().padLeft(2, '0')}';

    return includeCurrency ? '$amountText EGP' : amountText;
  }

  static String _formatThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
