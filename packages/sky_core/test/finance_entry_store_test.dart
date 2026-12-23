import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late File file;
  late FinanceEntryStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('finance_entry_store_test');
    file = File('${temp.path}/finance_entries.json');
    store = FinanceEntryStore(file);
  });

  tearDown(() async => temp.delete(recursive: true));

  test('add persists entries with incrementing ids and defaults', () async {
    final expense = await store.add(
      type: 'expense',
      amount: 450,
      category: 'food',
      note: 'groceries',
    );
    final income = await store.add(
      type: 'income',
      amount: 5000,
      category: 'salary',
      currency: 'USD',
      date: DateTime(2026, 12, 22),
    );

    expect(expense.id, 1);
    expect(expense.currency, 'INR'); // default
    expect(income.id, 2);
    expect(income.currency, 'USD');

    final loaded = await FinanceEntryStore(file).loadAll();
    expect(loaded.length, 2);
    expect(loaded[0].amount, 450);
    expect(loaded[0].note, 'groceries');
    expect(Periods.dayKey(loaded[1].date), '2026-12-22');
    expect(loaded[0].createdAt, isNotNull);
    expect(loaded[0].updatedAt, isNotNull);
  });

  test('validation: type, positive amount, category', () async {
    await expectLater(
      store.add(type: 'transfer', amount: 1, category: 'x'),
      throwsArgumentError,
    );
    await expectLater(
      store.add(type: 'expense', amount: 0, category: 'x'),
      throwsArgumentError,
    );
    await expectLater(
      store.add(type: 'expense', amount: -5, category: 'x'),
      throwsArgumentError,
    );
    await expectLater(
      store.add(type: 'expense', amount: 5, category: ''),
      throwsArgumentError,
    );
  });

  test('delete removes an entry', () async {
    await store.add(type: 'expense', amount: 1, category: 'a');
    expect(await store.delete(1), isTrue);
    expect(await store.delete(1), isFalse);
    expect(await store.loadAll(), isEmpty);
  });

  test('summary computes totals per currency within the range', () async {
    await store.add(
      type: 'expense',
      amount: 450,
      category: 'food',
      date: DateTime(2026, 12, 20),
    );
    await store.add(
      type: 'expense',
      amount: 150,
      category: 'food',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'expense',
      amount: 100,
      category: 'transport',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'income',
      amount: 5000,
      category: 'salary',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'expense',
      amount: 20,
      category: 'food',
      currency: 'USD',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'expense',
      amount: 999,
      category: 'outside',
      date: DateTime(2026, 12, 25),
    );

    final s = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 23),
    );
    expect(s.byCurrency.length, 2);

    final inr = s.byCurrency.firstWhere((c) => c.currency == 'INR');
    expect(inr.income, 5000);
    expect(inr.expenses, 700);
    expect(inr.net, 4300);
    expect(inr.byCategory, {'food': 600, 'transport': 100});

    final usd = s.byCurrency.firstWhere((c) => c.currency == 'USD');
    expect(usd.expenses, 20);
    expect(usd.income, 0);
  });

  test('summary groups by period and filters by type and category', () async {
    await store.add(
      type: 'expense',
      amount: 100,
      category: 'food',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'expense',
      amount: 200,
      category: 'food',
      date: DateTime(2026, 12, 23),
    );
    await store.add(
      type: 'expense',
      amount: 50,
      category: 'transport',
      date: DateTime(2026, 12, 23),
    );
    await store.add(
      type: 'income',
      amount: 1000,
      category: 'salary',
      date: DateTime(2026, 12, 23),
    );

    final byWeek = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      groupBy: 'week',
    );
    final inr = byWeek.byCurrency.first;
    expect(inr.byPeriod.map((p) => p.label), ['week of 2026-12-21']);
    expect(inr.byPeriod.first.expenses, 350);
    expect(inr.byPeriod.first.income, 1000);

    final expensesOnly = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      type: 'expense',
    );
    expect(expensesOnly.byCurrency.first.income, 0);
    expect(expensesOnly.byCurrency.first.expenses, 350);

    final foodOnly = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      category: 'food',
    );
    expect(foodOnly.byCurrency.first.expenses, 300);
    expect(foodOnly.byCurrency.first.byCategory, {'food': 300});
  });

  test('summary rejects an unknown group_by', () async {
    await expectLater(
      store.summary(
        DateTime(2026, 12, 23),
        DateTime(2026, 12, 23),
        groupBy: 'year',
      ),
      throwsArgumentError,
    );
  });

  test('query filters by day, range, type and category', () async {
    await store.add(
      type: 'expense',
      amount: 100,
      category: 'food',
      date: DateTime(2026, 12, 21),
    );
    await store.add(
      type: 'income',
      amount: 1000,
      category: 'salary',
      date: DateTime(2026, 12, 23),
    );

    expect(
      (await store.query(date: DateTime(2026, 12, 21))).map((e) => e.type),
      ['expense'],
    );
    expect(
      (await store.query(
        from: DateTime(2026, 12, 22),
        to: DateTime(2026, 12, 31),
      ))
          .map((e) => e.type),
      ['income'],
    );
    expect((await store.query(type: 'income')).length, 1);
    expect((await store.query(category: 'food')).length, 1);
    expect((await store.query()).length, 2);
  });

  test('summary on an empty range yields no currencies', () async {
    final s = await store.summary(
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 2),
    );
    expect(s.byCurrency, isEmpty);
  });

  group('update', () {
    test('edits fields in place; empty note clears; updatedAt bumps', () async {
      final entry = await store.add(
        type: 'expense',
        amount: 100,
        category: 'food',
        note: 'lunch',
      );
      final ok = await store.update(
        entry.id,
        amount: 150,
        category: 'fun',
        note: '',
      );
      expect(ok, isTrue);

      final loaded = (await store.loadAll()).single;
      expect(loaded.amount, 150);
      expect(loaded.category, 'fun');
      expect(loaded.note, isNull);
      expect(loaded.type, 'expense'); // untouched
      expect(loaded.updatedAt.isAfter(entry.updatedAt), isTrue);
    });

    test('can change type and date', () async {
      final entry = await store.add(
        type: 'expense',
        amount: 100,
        category: 'food',
      );
      expect(
        await store.update(
          entry.id,
          type: 'income',
          date: DateTime(2026, 1, 5),
        ),
        isTrue,
      );
      final loaded = (await store.loadAll()).single;
      expect(loaded.type, 'income');
      expect(Periods.dayKey(loaded.date), '2026-01-05');
    });

    test('validates type, amount, category; false for unknown id', () async {
      final entry = await store.add(
        type: 'expense',
        amount: 100,
        category: 'food',
      );
      await expectLater(
        store.update(entry.id, type: 'bonus'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(entry.id, amount: 0),
        throwsArgumentError,
      );
      await expectLater(
        store.update(entry.id, category: ' '),
        throwsArgumentError,
      );
      expect(await store.update(99, amount: 1), isFalse);
    });
  });
}
