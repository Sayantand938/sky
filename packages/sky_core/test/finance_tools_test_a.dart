part of 'finance_tools_test.dart';

void _registerFinanceCore() {
  test('exposes the consolidated finance tool schema', () {
    final list = build().tools;
    expect(list.map((tool) => tool.name), ['finance']);
    final tool = list.single;
    expect(tool.description, isNotEmpty);
    expect(tool.parameters['type'], 'object');
    expect(tool.parameters['additionalProperties'], false);
    expect(tool.parameters['required'], ['op']);
    final props =
        (tool.parameters['properties'] as Map).cast<String, Object?>();
    expect(
      (props['op'] as Map)['enum'],
      [
        'record_expense',
        'record_income',
        'update',
        'delete',
        'restore',
        'list',
        'balance',
        'summarize',
      ],
    );
    expect(
      props.keys,
      containsAll([
        'op',
        'id',
        'amountMinor',
        'category',
        'person',
        'place',
        'method',
        'description',
        'tags',
        'occurredAt',
        'from',
        'to',
        'type',
        'tag',
        'includeDeleted',
        'limit',
        'groupBy',
      ]),
    );
    expect((props['amountMinor'] as Map)['type'], 'integer');
    expect(
      ((props['method'] as Map)['enum'] as List),
      ['cash', 'online', 'upi', 'card', 'other', 'unspecified'],
    );
    expect((props['tags'] as Map)['type'], 'array');
    expect(((props['tags'] as Map)['items'] as Map)['type'], 'string');
    expect(tool.description.toLowerCase(), contains('paise'));
    expect(tool.description, contains('summarize'));
  });

  test('record_expense uses defaults and the injected clock', () async {
    final result = await call('record_expense', {'amountMinor': 25050});
    expect(result['error'], isNull);
    final tx = _transaction(result);
    expect(tx['id'], startsWith('txn_'));
    expect(tx['type'], 'expense');
    expect(tx['amountMinor'], 25050);
    expect(tx['amountDisplay'], '₹250.50');
    expect(tx['category'], isNull);
    expect(tx['person'], isNull);
    expect(tx['place'], isNull);
    expect(tx['description'], isNull);
    expect(tx['method'], 'unspecified');
    expect(tx['tags'], isEmpty);
    expect(tx['occurredAt'], '2026-01-01T10:00:00.000Z');
    expect(tx['createdAt'], '2026-01-01T10:00:00.000Z');
    expect(tx['updatedAt'], '2026-01-01T10:00:00.000Z');
    expect(tx['deletedAt'], isNull);
    expect(tx['isDeleted'], false);

    final stored = await repository.findById(tx['id'] as String);
    expect(stored, isNotNull);
    expect(stored!.amountMinor, 25050);
  });

  test('record_income stores all fields and normalizes inputs', () async {
    final result = await call('record_income', {
      'amountMinor': 100000,
      'category': ' Salary ',
      'person': ' Acme Corp ',
      'place': ' Office ',
      'method': 'CARD',
      'description': ' January pay ',
      'tags': ['work', ' pay ', 'work'],
      'occurredAt': '2026-01-02T05:30:00+05:30',
    });
    expect(result['error'], isNull);
    final tx = _transaction(result);
    expect(tx['id'], startsWith('txn_'));
    expect(tx['type'], 'income');
    expect(tx['amountMinor'], 100000);
    expect(tx['amountDisplay'], '₹1000.00');
    expect(tx['category'], 'Salary');
    expect(tx['person'], 'Acme Corp');
    expect(tx['place'], 'Office');
    expect(tx['method'], 'card');
    expect(tx['description'], 'January pay');
    expect(tx['tags'], ['work', 'pay']);
    expect(tx['occurredAt'], '2026-01-02T00:00:00.000Z');
    expect(tx['createdAt'], '2026-01-01T10:00:00.000Z');
    expect(tx['updatedAt'], '2026-01-01T10:00:00.000Z');
  });

  test('record without category infers it from description keywords', () async {
    final lunch = _transaction(await recordExpense(25000, extra: {
      'method': 'cash',
      'description': 'Spent on lunch',
    }));
    expect(lunch['category'], 'Food');
    final stored = await repository.findById(lunch['id'] as String);
    expect(stored!.category, 'Food');

    final cab = _transaction(await recordExpense(30000, extra: {
      'description': 'Cab fare',
    }));
    expect(cab['category'], 'Travel');

    final salary = _transaction(await call('record_income', {
      'amountMinor': 5000000,
      'description': 'Monthly salary',
    }));
    expect(salary['category'], 'Salary');
  });

  test('record keeps explicit category and leaves unmatched uncategorized',
      () async {
    final explicit = _transaction(await recordExpense(25000, extra: {
      'category': 'Snacks',
      'description': 'Lunch snacks',
    }));
    expect(explicit['category'], 'Snacks');

    final unmatched = _transaction(await recordExpense(25000, extra: {
      'description': 'Bought a notebook',
    }));
    expect(unmatched['category'], isNull);
  });

  test('validation errors return error JSON without throwing', () async {
    for (final bad in [0, -1, -100, 10.5, '25050', true, null]) {
      final result = await call('record_expense', {'amountMinor': bad});
      expect(result.containsKey('error'), isTrue, reason: '$bad');
      expect(result['error'], contains('amountMinor'));
    }
    expect((await call('record_income', {'amountMinor': 0}))['error'], isNotNull);
    expect((await call('record_expense'))['error'], isNotNull);

    final badCategory = await recordExpense(100, extra: {'category': 5});
    expect(badCategory['error'], isNotNull);
    expect((await recordExpense(100, extra: {'person': 5}))['error'], isNotNull);
    expect((await recordExpense(100, extra: {'place': 5}))['error'], isNotNull);
    expect(
      (await recordExpense(100, extra: {'description': 5}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'category': 'a' * 41}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'method': 'bitcoin'}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'method': 5}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'tags': 'food'}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'tags': ['ok', 5]}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'tags': ['   ']}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'tags': ['x' * 41]}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {
        'tags': List.generate(21, (i) => 't$i'),
      }))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'occurredAt': 'not-a-date'}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'occurredAt': 123}))['error'],
      isNotNull,
    );
    expect(
      (await recordExpense(100, extra: {'amountMinor': 10.5}))['error'],
      isNotNull,
    );

    final listed = await call('list_transactions');
    expect(listed['count'], 0);

    expect((await call('list_transactions', {'type': 'refund'}))['error'],
        isNotNull);
    expect((await call('list_transactions', {'method': 'bitcoin'}))['error'],
        isNotNull);
    expect(
      (await call('list_transactions', {'category': 5}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {'category': '  '}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {'includeDeleted': 'yes'}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {'limit': '10'}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {'limit': 1.5}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {'from': 'bad'}))['error'],
      isNotNull,
    );
    expect(
      (await call('list_transactions', {
        'from': '2026-01-02T00:00:00Z',
        'to': '2026-01-01T00:00:00Z',
      }))['error'],
      isNotNull,
    );

    expect((await call('update_transaction', {'id': 'txn_missing'}))['error'],
        isNotNull);
    expect((await call('update_transaction', {'id': ''}))['error'], isNotNull);
    expect((await call('update_transaction', {'id': 5}))['error'], isNotNull);

    expect((await call('delete_transaction', {'id': 'txn_missing'}))['error'],
        isNotNull);
    expect((await call('delete_transaction', {'id': ''}))['error'], isNotNull);
    expect((await call('restore_transaction', {'id': 'txn_missing'}))['error'],
        isNotNull);
    expect(
      (await call('restore_transaction', {'id': 'txn_x'}))['error'],
      isNotNull,
    );

    expect((await call('get_balance', {'from': 'bad'}))['error'], isNotNull);
    expect(
      (await call('get_balance', {
        'from': '2026-01-02T00:00:00Z',
        'to': '2026-01-01T00:00:00Z',
      }))['error'],
      isNotNull,
    );
  });
}
