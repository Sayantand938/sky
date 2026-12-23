import 'package:sky_core/sky_core.dart';

import 'sky_seed.dart';

Future<void> main() async {
  final ctx = await seed();
  print(
    'Seeded ${ctx.timeEntries.length} time, '
    '${ctx.finEntries.length} finance entries; '
    'journal days: ${ctx.journalDays.length}',
  );
  print('Period: ${ctx.first} .. ${ctx.last}');
  final backend = makeBackend(ctx);

  final expenses =
      ctx.finEntries.where((e) => e.type == 'expense').toList();

  // ---- U6: jq anomaly detection (amount > 2x average expense) ----
  final totalExp = expenses.fold(0.0, (a, e) => a + e.amount);
  final avgExp = totalExp / expenses.length;
  final anomalies = expenses.where((e) => e.amount > 2 * avgExp).toList();
  final anomSum = anomalies.fold(0.0, (a, e) => a + e.amount);
  print('\n=== U6: jq anomaly (amount > 2x avg expense) ===');
  print(
    'EXPECTED: avg=${avgExp.toStringAsFixed(2)} count=${anomalies.length} '
    'sum=${anomSum.toStringAsFixed(0)}',
  );
  final r6 = await backend.replyTo([
    msg(
      1,
      'Using jq on my finance data: find all expense entries whose amount '
      'is more than double the average expense amount. How many are there, '
      'and what is their total? Use the tools for all math.',
    ),
  ]);
  print('SKY: $r6');

  // ---- U7: journal written but no time tracked (last 14 days) ----
  final tbd = ctx.timeByDay();
  final last14 = ctx.days.sublist(16);
  final jNoTime =
      last14
          .where(
            (d) =>
                ctx.meJournalDays.contains(Periods.dayKey(d)) &&
                !tbd.containsKey(Periods.dayKey(d)),
          )
          .map(Periods.dayKey)
          .toList();
  print('\n=== U7: journal but no time, last 14 days ===');
  print('EXPECTED: ${jNoTime.length} days: $jNoTime');
  final r7 = await backend.replyTo([
    msg(
      1,
      'Between ${Periods.dayKey(last14.first)} and ${ctx.last}: on which '
      'days did I write a journal entry but track no time at all? List '
      'the dates. Use the tools.',
    ),
  ]);
  print('SKY: $r7');

  // ---- U8: weekend vs weekday average daily spend ----
  final sbd = ctx.spendByDay();
  final weekends =
      ctx.days.where((d) => d.weekday >= 6).toList();
  final weekdays =
      ctx.days.where((d) => d.weekday < 6).toList();
  print('\n=== U8: weekend vs weekday avg daily expense ===');
  print(
    'EXPECTED: weekend=${weekends.length}d avg=${ctx.avgSpend(weekends, sbd).toStringAsFixed(2)}; '
    'weekday=${weekdays.length}d avg=${ctx.avgSpend(weekdays, sbd).toStringAsFixed(2)}',
  );
  final r8 = await backend.replyTo([
    msg(
      1,
      'Over ${ctx.first} to ${ctx.last}: do I spend more per day on '
      'weekends than on weekdays? Give me the average daily expense for '
      'weekend days versus weekday days. Use jq for the weekday '
      'classification if you can, and the tools for all math.',
    ),
  ]);
  print('SKY: $r8');

  // ---- U9: cumulative expense crossing ----
  final threshold = ((totalExp * 0.7) / 1000).round() * 1000;
  var cum = 0.0;
  String? crossDay;
  for (final d in ctx.days) {
    cum += sbd[Periods.dayKey(d)] ?? 0;
    if (cum > threshold) {
      crossDay = Periods.dayKey(d);
      break;
    }
  }
  print('\n=== U9: cumulative crossing Rs$threshold ===');
  print('EXPECTED: total=${totalExp.toStringAsFixed(0)} first cross: $crossDay');
  final r9 = await backend.replyTo([
    msg(
      1,
      'On which date did my cumulative expenses first cross Rs$threshold '
      'over the period ${ctx.first} to ${ctx.last}? Use the tools for '
      'all the math.',
    ),
  ]);
  print('SKY: $r9');

  // ---- U10: hours per 100 rupees for overlap categories ----
  final timeCats = <String, Duration>{};
  for (final e in ctx.timeEntries) {
    timeCats.update(
      e.category,
      (v) => v + e.duration(),
      ifAbsent: () => e.duration(),
    );
  }
  final spendCats = <String, double>{};
  for (final e in expenses) {
    spendCats.update(
      e.category,
      (v) => v + e.amount,
      ifAbsent: () => e.amount,
    );
  }
  final overlap =
      timeCats.keys.where((c) => (spendCats[c] ?? 0) > 0).toList();
  final ratios = overlap.map((c) {
    final h = timeCats[c]!.inSeconds / 3600;
    return MapEntry(c, h / spendCats[c]! * 100);
  }).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  print('\n=== U10: hours per 100 rupees, overlap categories ===');
  print(
    'EXPECTED: ' +
        ratios
            .map(
              (r) =>
                  '${r.key}=${r.value.toStringAsFixed(2)} '
                  '(${(timeCats[r.key]!.inSeconds / 3600).toStringAsFixed(2)}h/'
                  '${spendCats[r.key]!.toStringAsFixed(0)})',
            )
            .join('; '),
  );
  final r10 = await backend.replyTo([
    msg(
      1,
      'For the categories that appear in both my time tracking and my '
      'spending, rank them by tracked hours per 100 rupees spent, most '
      'first. Use calculate for the divisions.',
    ),
  ]);
  print('SKY: $r10');

  ctx.dir.deleteSync(recursive: true);
  print('\ncleaned up ${ctx.dir.path}');
}
