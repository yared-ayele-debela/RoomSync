import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/utils/money_utils.dart';

void main() {
  test('parseToCents parses decimal strings in pure integers', () {
    expect(MoneyUtils.parseToCents('19.99'), 1999);
    expect(MoneyUtils.parseToCents('12.5'), 1250);
    expect(MoneyUtils.parseToCents('100'), 10000);
    expect(MoneyUtils.parseToCents('0.01'), 1);
    expect(MoneyUtils.parseToCents('0'), 0);

    expect(MoneyUtils.parseToCents('-1.00'), isNull);
    expect(MoneyUtils.parseToCents('12.345'), isNull);
    expect(MoneyUtils.parseToCents('abc'), isNull);
    expect(MoneyUtils.parseToCents(''), isNull);
  });

  test('parsePercentageToBps enforces 0..10000 range', () {
    expect(MoneyUtils.parsePercentageToBps('33.33'), 3333);
    expect(MoneyUtils.parsePercentageToBps('50'), 5000);
    expect(MoneyUtils.parsePercentageToBps('100.00'), 10000);
    expect(MoneyUtils.parsePercentageToBps('0'), 0);

    expect(MoneyUtils.parsePercentageToBps('100.01'), isNull);
    expect(MoneyUtils.parsePercentageToBps('-5'), isNull);
  });

  test('formatCents formats positive and negative values accurately', () {
    expect(MoneyUtils.formatCents(1999, currencyCode: 'USD'), r'$19.99');
    expect(MoneyUtils.formatCents(-505, currencyCode: 'EUR'), '-€5.05');
    expect(MoneyUtils.formatCents(100, currencyCode: 'GBP'), '£1.00');
    expect(MoneyUtils.formatCents(250, currencyCode: 'CAD'), 'CAD 2.50');
  });

  test('previewEqualSplit matches backend deterministic remainder order', () {
    final result = MoneyUtils.previewEqualSplit(1000, [30, 10, 20]);

    expect(result, {10: 334, 20: 333, 30: 333});
  });

  test('previewPercentageSplit uses Largest Remainder Method cleanly', () {
    final result = MoneyUtils.previewPercentageSplit(1000, {
      1: 3333,
      2: 3333,
      3: 3334,
    });

    expect(result, {1: 333, 2: 333, 3: 334});
  });
}
