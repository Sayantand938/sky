part of 'finance_tools_test.dart';

void _registerFinanceListing() {
  test('unexpected repository errors return error JSON', () async {
    final throwingTools = FinanceTools(_ThrowingRepository(), now: () => current);
    final tool = throwingTools.tools.single;
    final cases = <Map<String, Object?>>[
      {'op': 'record_expense', 'amountMinor': 100},
      {'op': 'record_income', 'amountMinor': 100},
      {'op': 'list'},
      {'op': 'update', 'id': 'txn_x'},
      {'op': 'delete', 'id': 'txn_x'},
      {'op': 'restore', 'id': 'txn_x'},
      {'op': 'balance'},
      {'op': 'summarize', 'groupBy': 'category'},
    ];
    for (final args in cases) {
      final raw = await tool.call(args);
      final decoded = _decode(raw);
      expect(decoded['error'], contains('boom'), reason: '${args['op']}');
    }
  });

  test('list_transactions filters, orders and paginates', () async {
    final t1 = _transaction(await recordExpense(1000, extra: {
      'category': 'Food',
      'person': 'Alice',
      'place': 'Home',
      'method': 'upi',
      'tags': ['groceries', 'home'],
      'occurredAt': '2026-01-01T10:00:00Z',
    }));
    final t2 = _transaction(await call('record_income', {
      'amountMinor': 5000,
      'category': 'Salary',
      'person': 'Acme',
      'place': 'Office',
      'method': 'card',
      'tags': ['work'],
      'occurredAt': '2026-01-02T10:00:00Z',
    }));
    final t3 = _transaction(await recordExpense(2000, extra: {
      'category': 'food',
      'person': 'bob',
      'place': 'Cafe',
      'method': 'cash',
      'tags': ['lunch'],
      'occurredAt': '2026-01-03T10:00:00Z',
    }));
    final t4 = _transaction(await recordExpense(3000, extra: {
      'category': 'Food',
      'person': 'Alice',
      'place': 'Home',
      'method': 'upi',
      'tags': ['groceries'],
      'occurredAt': '2026-01-04T10:00:00Z',
    }));
    await call('delete_transaction', {'id': t4['id']});

    final all = await call('list_transactions');
    expect(all['count'], 3);
    expect(
      _transactions(all).map((tx) => tx['id']).toList(),
      [t3['id'], t2['id'], t1['id']],
    );

    final withDeleted =
        await call('list_transactions', {'includeDeleted': true});
    expect(withDeleted['count'], 4);
    expect(
      _transactions(withDeleted).map((tx) => tx['id']).toList(),
      [t4['id'], t3['id'], t2['id'], t1['id']],
    );

    final fromInclusive = await call('list_transactions', {
      'from': '2026-01-02T10:00:00Z',
    });
    expect(
      _transactions(fromInclusive).map((tx) => tx['id']).toList(),
      [t3['id'], t2['id']],
    );

    final toExclusive = await call('list_transactions', {
      'to': '2026-01-03T10:00:00Z',
    });
    expect(
      _transactions(toExclusive).map((tx) => tx['id']).toList(),
      [t2['id'], t1['id']],
    );

    final range = await call('list_transactions', {
      'from': '2026-01-02T10:00:00Z',
      'to': '2026-01-04T10:00:00Z',
    });
    expect(
      _transactions(range).map((tx) => tx['id']).toList(),
      [t3['id'], t2['id']],
    );

    final income = await call('list_transactions', {'type': 'income'});
    expect(_transactions(income).map((tx) => tx['id']).toList(), [t2['id']]);

    final expenses = await call('list_transactions', {'type': 'EXPENSE'});
    expect(
      _transactions(expenses).map((tx) => tx['id']).toList(),
      [t3['id'], t1['id']],
    );

    final category = await call('list_transactions', {'category': 'FOOD'});
    expect(
      _transactions(category).map((tx) => tx['id']).toList(),
      [t3['id'], t1['id']],
    );

    final person = await call('list_transactions', {'person': 'alice'});
    expect(_transactions(person).map((tx) => tx['id']).toList(), [t1['id']]);

    final place = await call('list_transactions', {'place': 'home'});
    expect(_transactions(place).map((tx) => tx['id']).toList(), [t1['id']]);

    final upi = await call('list_transactions', {'method': 'upi'});
    expect(_transactions(upi).map((tx) => tx['id']).toList(), [t1['id']]);

    final tag = await call('list_transactions', {'tag': 'groceries'});
    expect(_transactions(tag).map((tx) => tx['id']).toList(), [t1['id']]);

    final limitOne = await call('list_transactions', {'limit': 1});
    expect(limitOne['count'], 1);
    expect(_transactions(limitOne).single['id'], t3['id']);

    final clampedLow = await call('list_transactions', {'limit': 0});
    expect(clampedLow['count'], 1);
    final clampedHigh = await call('list_transactions', {'limit': 500});
    expect(clampedHigh['count'], 3);
  });
}
