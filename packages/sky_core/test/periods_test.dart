import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  test('dayKey formats local YYYY-MM-DD', () {
    expect(Periods.dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(Periods.dayKey(DateTime(2026, 12, 23, 14, 30)), '2026-12-23');
  });

  test('day label is the day key', () {
    expect(
      Periods.label(DateTime(2026, 12, 23, 14, 30), 'day'),
      '2026-12-23',
    );
  });

  test('week label is the Monday of the containing week', () {
    // 2026-12-23 is a Wednesday; its Monday is 2026-12-21.
    expect(
      Periods.label(DateTime(2026, 12, 23), 'week'),
      'week of 2026-12-21',
    );
    // A Monday labels itself.
    expect(
      Periods.label(DateTime(2026, 12, 21), 'week'),
      'week of 2026-12-21',
    );
    // A Sunday belongs to the week started the previous Monday.
    expect(
      Periods.label(DateTime(2026, 12, 27), 'week'),
      'week of 2026-12-21',
    );
  });

  test('month label is YYYY-MM', () {
    expect(Periods.label(DateTime(2026, 12, 23), 'month'), '2026-12');
    expect(Periods.label(DateTime(2026, 1, 5), 'month'), '2026-01');
  });

  test('unknown group_by throws', () {
    expect(
      () => Periods.label(DateTime(2026, 12, 23), 'year'),
      throwsArgumentError,
    );
  });

  test('isPeriod distinguishes period groupings', () {
    expect(Periods.isPeriod('day'), isTrue);
    expect(Periods.isPeriod('week'), isTrue);
    expect(Periods.isPeriod('month'), isTrue);
    expect(Periods.isPeriod('category'), isFalse);
  });
}
