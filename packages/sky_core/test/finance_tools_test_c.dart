part of 'finance_tools_test.dart';

void _registerFinanceMutations() {
  test('update_transaction changes provided fields and clearing works',
      () async {
    current = DateTime.utc(2026, 1, 1, 10);
    final created = _transaction(await recordExpense(1000, extra: {
      'category': 'Food',
      'person': 'Alice',
      'place': 'Home',
      'method': 'upi',
      'description': 'Lunch',
      'tags': ['lunch', 'work'],
      'occurredAt': '2026-01-01T09:00:00Z',
    }));
    final id = created['id'] as String;

    current = DateTime.utc(2026, 2, 1, 12);
    final updatedResult = await call('update_transaction', {
      'id': id,
      'amountMinor': 25050,
      'category': ' Travel ',
      'person': ' Bob ',
      'place': ' Mumbai ',
      'method': 'card',
      'description': ' Train ticket ',
      'tags': ['trip', 'train', 'trip'],
      'occurredAt': '2026-01-15T06:00:00+05:30',
    });
    expect(updatedResult['error'], isNull);
    final updated = _transaction(updatedResult);
    expect(updated['id'], id);
    expect(updated['type'], 'expense');
    expect(updated['amountMinor'], 25050);
    expect(updated['amountDisplay'], '₹250.50');
    expect(updated['category'], 'Travel');
    expect(updated['person'], 'Bob');
    expect(updated['place'], 'Mumbai');
    expect(updated['method'], 'card');
    expect(updated['description'], 'Train ticket');
    expect(updated['tags'], ['trip', 'train']);
    expect(updated['occurredAt'], '2026-01-15T00:30:00.000Z');
    expect(updated['createdAt'], '2026-01-01T10:00:00.000Z');
    expect(updated['updatedAt'], '2026-02-01T12:00:00.000Z');

    final partial = _transaction(
      await call('update_transaction', {'id': id, 'person': 'Carol'}),
    );
    expect(partial['person'], 'Carol');
    expect(partial['category'], 'Travel');
    expect(partial['amountMinor'], 25050);

    final cleared = _transaction(await call('update_transaction', {
      'id': id,
      'category': null,
      'person': null,
      'place': '   ',
      'description': '',
      'tags': null,
      'method': null,
    }));
    expect(cleared['category'], isNull);
    expect(cleared['person'], isNull);
    expect(cleared['place'], isNull);
    expect(cleared['description'], isNull);
    expect(cleared['tags'], isEmpty);
    expect(cleared['method'], 'unspecified');
    expect(cleared['amountMinor'], 25050);

    final immutable = await call('update_transaction', {
      'id': id,
      'type': 'income',
    });
    expect(immutable['error'], isNotNull);
    final unchanged = await repository.findById(id);
    expect(unchanged!.type, TransactionType.expense);

    expect((await call('update_transaction', {'id': id, 'amountMinor': 0}))
        ['error'], isNotNull);
    expect((await call('update_transaction', {'id': id, 'amountMinor': 1.5}))
        ['error'], isNotNull);
    expect((await call('update_transaction', {'id': id, 'method': 'bogus'}))
        ['error'], isNotNull);
    expect((await call('update_transaction', {'id': id, 'tags': 'nope'}))
        ['error'], isNotNull);
    expect((await call('update_transaction', {
      'id': id,
      'occurredAt': 'nope',
    }))['error'], isNotNull);

    await call('delete_transaction', {'id': id});
    final afterDelete = await call('update_transaction', {
      'id': id,
      'amountMinor': 500,
    });
    expect(afterDelete['error'], 'Transaction is deleted; restore it first.');
    expect((await repository.findById(id))!.amountMinor, 25050);
  });

  test('delete and restore soft-delete behavior and errors', () async {
    current = DateTime.utc(2026, 1, 1, 10);
    final id = _transaction(await recordExpense(500))['id'] as String;

    final activeRestore = await call('restore_transaction', {'id': id});
    expect(activeRestore['error'], isNotNull);

    current = DateTime.utc(2026, 1, 2, 8);
    final deleted = await call('delete_transaction', {'id': id});
    expect(deleted['deleted'], id);
    expect(deleted['deletedAt'], '2026-01-02T08:00:00.000Z');

    final stored = await repository.findById(id);
    expect(stored, isNotNull);
    expect(stored!.isDeleted, isTrue);
    expect(stored.deletedAt, DateTime.utc(2026, 1, 2, 8));
    expect(stored.updatedAt, DateTime.utc(2026, 1, 2, 8));

    final listed = await call('list_transactions');
    expect(listed['count'], 0);
    final listedDeleted =
        await call('list_transactions', {'includeDeleted': true});
    expect(listedDeleted['count'], 1);

    final doubleDelete = await call('delete_transaction', {'id': id});
    expect(doubleDelete['error'], isNotNull);

    current = DateTime.utc(2026, 1, 3, 9);
    final restored = await call('restore_transaction', {'id': id});
    expect(restored['restored'], id);
    final afterRestore = await repository.findById(id);
    expect(afterRestore!.isDeleted, isFalse);
    expect(afterRestore.deletedAt, isNull);
    expect(afterRestore.updatedAt, DateTime.utc(2026, 1, 3, 9));
    expect((await call('list_transactions'))['count'], 1);

    final secondRestore = await call('restore_transaction', {'id': id});
    expect(secondRestore['error'], isNotNull);
  });

  test('get_balance summarizes income, expense and net excluding deleted',
      () async {
    await call('record_income', {
      'amountMinor': 100000,
      'occurredAt': '2026-01-01T10:00:00Z',
    });
    await recordExpense(25050, extra: {'occurredAt': '2026-01-02T10:00:00Z'});
    await recordExpense(5000, extra: {'occurredAt': '2026-01-03T10:00:00Z'});
    final deletedIncome = _transaction(await call('record_income', {
      'amountMinor': 1000,
      'occurredAt': '2026-01-04T10:00:00Z',
    }));
    await call('delete_transaction', {'id': deletedIncome['id']});

    final overall = await call('get_balance');
    expect(overall['error'], isNull);
    expect(overall['incomeMinor'], 100000);
    expect(overall['expenseMinor'], 30050);
    expect(overall['balanceMinor'], 69950);
    expect(overall['incomeDisplay'], '₹1000.00');
    expect(overall['expenseDisplay'], '₹300.50');
    expect(overall['balanceDisplay'], '₹699.50');
    expect(overall['count'], 3);
    expect(overall.containsKey('from'), isFalse);
    expect(overall.containsKey('to'), isFalse);

    final ranged = await call('get_balance', {
      'from': '2026-01-02T10:00:00Z',
      'to': '2026-01-04T10:00:00Z',
    });
    expect(ranged['incomeMinor'], 0);
    expect(ranged['expenseMinor'], 30050);
    expect(ranged['balanceMinor'], -30050);
    expect(ranged['balanceDisplay'], '-₹300.50');
    expect(ranged['count'], 2);
    expect(ranged['from'], '2026-01-02T10:00:00.000Z');
    expect(ranged['to'], '2026-01-04T10:00:00.000Z');
  });
}
