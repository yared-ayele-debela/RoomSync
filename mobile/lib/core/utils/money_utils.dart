/// Pure-integer money and percentage utilities (zero floating-point arithmetic).
class MoneyUtils {
  const MoneyUtils._();

  static const int totalBasisPoints = 10000;

  static final RegExp _decimalPattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

  /// Parses a non-negative decimal string (e.g. "19.99", "12.5", "100")
  /// into integer minor units (cents). Returns null if invalid.
  static int? parseToCents(String input) {
    final trimmed = input.trim();
    final match = _decimalPattern.firstMatch(trimmed);
    if (match == null) {
      return null;
    }

    final wholePart = int.tryParse(match.group(1)!);
    if (wholePart == null) {
      return null;
    }

    final fracRaw = match.group(2) ?? '';
    final fracPadded = fracRaw.padRight(2, '0');
    final fracPart = int.tryParse(fracPadded);
    if (fracPart == null) {
      return null;
    }

    return wholePart * 100 + fracPart;
  }

  /// Parses a percentage string between 0 and 100 (up to 2 decimals)
  /// into integer basis points (100.00% = 10000). Returns null if invalid.
  static int? parsePercentageToBps(String input) {
    final bps = parseToCents(input);
    if (bps == null || bps < 0 || bps > totalBasisPoints) {
      return null;
    }
    return bps;
  }

  /// Formats integer cents for display without using floating-point division.
  static String formatCents(int cents, {String currencyCode = 'USD'}) {
    final sign = cents < 0 ? '-' : '';
    final absCents = cents.abs();
    final whole = absCents ~/ 100;
    final frac = (absCents % 100).toString().padLeft(2, '0');
    final code = currencyCode.toUpperCase();

    return switch (code) {
      'USD' => '$sign\$$whole.$frac',
      'EUR' => '$sign€$whole.$frac',
      'GBP' => '$sign£$whole.$frac',
      _ => '$sign$code $whole.$frac',
    };
  }

  /// Formats integer cents into a plain decimal string for form fields (e.g. "19.99").
  static String formatCentsInput(int cents) {
    final absCents = cents.abs();
    final whole = absCents ~/ 100;
    final frac = (absCents % 100).toString().padLeft(2, '0');
    return '$whole.$frac';
  }

  /// Formats integer basis points (e.g. 3333 -> "33.33%").
  static String formatBps(int bps) {
    final whole = bps ~/ 100;
    final frac = (bps % 100).toString().padLeft(2, '0');
    return '$whole.$frac%';
  }

  /// Formats integer basis points into a plain input string (e.g. 3333 -> "33.33").
  static String formatBpsInput(int bps) {
    final whole = bps ~/ 100;
    final frac = (bps % 100).toString().padLeft(2, '0');
    return '$whole.$frac';
  }

  /// Mirrors backend deterministic equal-split remainder distribution (sorted by userId ASC).
  static Map<int, int> previewEqualSplit(int totalCents, List<int> userIds) {
    if (totalCents <= 0 || userIds.isEmpty) {
      return const {};
    }

    final sorted = userIds.toSet().toList()..sort();
    final count = sorted.length;
    final base = totalCents ~/ count;
    final remainder = totalCents % count;

    final result = <int, int>{};
    for (var i = 0; i < count; i++) {
      result[sorted[i]] = base + (i < remainder ? 1 : 0);
    }
    return result;
  }

  /// Mirrors backend Largest Remainder Method (Hamilton) in pure integers.
  static Map<int, int> previewPercentageSplit(
    int totalCents,
    Map<int, int> bpsByUserId,
  ) {
    if (totalCents <= 0 || bpsByUserId.isEmpty) {
      return const {};
    }

    final sumBps = bpsByUserId.values.fold<int>(0, (acc, value) => acc + value);
    if (sumBps != totalBasisPoints) {
      return const {};
    }

    final rows = bpsByUserId.entries.map((entry) {
      final numerator = totalCents * entry.value;
      return (
        userId: entry.key,
        floor: numerator ~/ totalBasisPoints,
        remainder: numerator % totalBasisPoints,
      );
    }).toList();

    final allocated = rows.fold<int>(0, (acc, row) => acc + row.floor);
    final leftover = totalCents - allocated;

    rows.sort((a, b) {
      final remCompare = b.remainder.compareTo(a.remainder);
      if (remCompare != 0) {
        return remCompare;
      }
      return a.userId.compareTo(b.userId);
    });

    final result = <int, int>{};
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      result[row.userId] = row.floor + (i < leftover ? 1 : 0);
    }
    return result;
  }
}
