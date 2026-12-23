import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:sky/secrets.dart';
import 'package:sky/sky_persona.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

class TapClient extends http.BaseClient {
  TapClient(this.inner);
  final http.Client inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request is http.Request) {
      final body =
          jsonDecode(utf8.decode(request.bodyBytes))
              as Map<String, dynamic>;
      for (final m in body['messages'] as List) {
        if (m is Map<String, dynamic>) {
          final calls = m['tool_calls'];
          if (calls is List) {
            for (final c in calls) {
              final fn = (c as Map<String, dynamic>)['function'];
              print('  [tool] ${fn['name']}(${fn['arguments']})');
            }
          }
        }
      }
    }
    return inner.send(request);
  }
}

/// Deterministic LCG so the seed (and every expected answer) is
/// reproducible.
class Lcg {
  Lcg(this.s);
  int s;
  int next(int max) {
    s = (s * 1103515245 + 12345) % 2147483648;
    return s % max;
  }
}

class SeedCtx {
  SeedCtx({
    required this.dir,
    required this.days,
    required this.today,
    required this.timeEntries,
    required this.finEntries,
    required this.journalDays,
    required this.meJournalDays,
  });

  final Directory dir;
  final List<DateTime> days;
  final DateTime today;
  final List<TimeEntry> timeEntries;
  final List<FinanceEntry> finEntries;
  final Set<String> journalDays;
  final Set<String> meJournalDays;

  String get first => Periods.dayKey(days.first);
  String get last => Periods.dayKey(days.last);

  double sumFin(bool Function(FinanceEntry) pred) {
    var total = 0.0;
    for (final e in finEntries) {
      if (pred(e)) total += e.amount;
    }
    return total;
  }

  Duration sumTime(bool Function(TimeEntry) pred) {
    var total = Duration.zero;
    for (final e in timeEntries) {
      if (pred(e)) total += e.duration();
    }
    return total;
  }

  Map<String, Duration> timeByDay() {
    final m = <String, Duration>{};
    for (final e in timeEntries) {
      final k = Periods.dayKey(e.start);
      m.update(k, (v) => v + e.duration(), ifAbsent: () => e.duration());
    }
    return m;
  }

  Map<String, double> spendByDay() {
    final m = <String, double>{};
    for (final e in finEntries.where((e) => e.type == 'expense')) {
      final k = Periods.dayKey(e.date);
      m.update(k, (v) => v + e.amount, ifAbsent: () => e.amount);
    }
    return m;
  }

  double avgSpend(Iterable<DateTime> ds, Map<String, double> spend) {
    final list = ds.toList();
    if (list.isEmpty) return 0;
    var total = 0.0;
    for (final d in list) {
      total += spend[Periods.dayKey(d)] ?? 0;
    }
    return total / list.length;
  }
}

String hrs(Duration d) => (d.inSeconds / 3600).toStringAsFixed(2);

Future<SeedCtx> seed() async {
  final dir = Directory('/tmp/sky_ultra');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync();

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final days = List.generate(
    30,
    (i) => today.subtract(Duration(days: 29 - i)),
  );
  final rng = Lcg(42);

  final timeStore = TimeEntryStore(File('${dir.path}/time_entries.json'));
  final financeStore = FinanceEntryStore(
    File('${dir.path}/finance_entries.json'),
  );
  final journalStore = JournalStore(Directory('${dir.path}/journal'));

  const cats = ['flutter', 'work', 'errands', 'reading', 'exercise'];
  const fcats = ['food', 'transport', 'coffee', 'shopping', 'bills'];
  const overlap = ['reading', 'exercise', 'work', 'flutter'];
  final meJournalDays = <String>{};

  for (final day in days) {
    // Rest days: no time entries (~1 in 6).
    if (rng.next(6) != 0) {
      final n = 2 + rng.next(3);
      for (var i = 0; i < n; i++) {
        final cat = cats[rng.next(cats.length)];
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          8 + rng.next(12),
          15 * rng.next(4),
        );
        final durMin = 15 * (1 + rng.next(12));
        final tags = <String>[];
        if (cat == 'flutter' && rng.next(10) < 7) tags.add('sky-app');
        if (cat == 'work' && rng.next(2) == 0) tags.add('deep-work');
        await timeStore.add(
          start: start,
          stop: start.add(Duration(minutes: durMin)),
          category: cat,
          tags: tags,
        );
      }
    }
    // Expenses every day.
    final m = 1 + rng.next(3);
    for (var i = 0; i < m; i++) {
      final cat = fcats[rng.next(fcats.length)];
      final amount = (5 + rng.next(75)) * 10;
      await financeStore.add(
        type: 'expense',
        amount: amount.toDouble(),
        category: cat,
        date: day,
      );
    }
    // Overlapping-category expenses (~1 in 3 days).
    if (rng.next(3) == 0) {
      final cat = overlap[rng.next(overlap.length)];
      final amount = (10 + rng.next(50)) * 10;
      await financeStore.add(
        type: 'expense',
        amount: amount.toDouble(),
        category: cat,
        date: day,
        note: 'overlap seed',
      );
    }
    // Journal on ~1 in 3 days.
    if (rng.next(3) == 0) {
      final author = rng.next(2) == 0
          ? JournalStore.authorSky
          : JournalStore.authorMe;
      if (author == JournalStore.authorMe) {
        meJournalDays.add(Periods.dayKey(day));
      }
      await journalStore.addEntry(
        day,
        author,
        'Journal entry for ${Periods.dayKey(day)}.',
        at: DateTime(day.year, day.month, day.day, 20),
      );
    }
  }
  await financeStore.add(
    type: 'income',
    amount: 5000,
    category: 'salary',
    date: days.first,
  );
  await financeStore.add(
    type: 'income',
    amount: 2200,
    category: 'freelance',
    date: days[15],
  );
  await financeStore.add(
    type: 'income',
    amount: 180,
    category: 'interest',
    date: days[25],
  );

  final memory = MemoryStore(dir);
  await memory.save(
    'me',
    '# Me\n- Name: Sayantan',
    summary: 'Me: Sayantan',
  );

  final timeEntries = await timeStore.loadAll();
  final finEntries = await financeStore.loadAll();
  final jDays = <String>{};
  for (final d in days) {
    if (await journalStore.readDay(d) != null) {
      jDays.add(Periods.dayKey(d));
    }
  }

  return SeedCtx(
    dir: dir,
    days: days,
    today: today,
    timeEntries: timeEntries,
    finEntries: finEntries,
    journalDays: jDays,
    meJournalDays: meJournalDays,
  );
}

MistralSkyBackend makeBackend(SeedCtx ctx) => MistralSkyBackend(
  apiKey: mistralApiKey,
  client: TapClient(http.Client()),
  systemPrompt: skyPersonaPrompt,
  memory: MemoryStore(ctx.dir),
  timeEntries: TimeEntryStore(File('${ctx.dir.path}/time_entries.json')),
  financeEntries: FinanceEntryStore(
    File('${ctx.dir.path}/finance_entries.json'),
  ),
  journal: JournalStore(Directory('${ctx.dir.path}/journal')),
  jq: JqRunner(),
);

ChatMessage msg(int id, String text) => ChatMessage(
  id: id,
  author: MessageAuthor.me,
  text: text,
  sentAt: DateTime.now(),
);
