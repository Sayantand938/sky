import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

import 'support/transaction_test_support.dart';

void main() {
  group('DriftTransactionRepository', () {
    late AppDatabase db;
    late DriftTransactionRepository repository;

    setUp(() {
      db = AppDatabase.memory();
      repository = DriftTransactionRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('inserts, finds and updates a transaction', () async {
      final at = DateTime.utc(2026, 2, 3, 10, 15);
      final transaction = makeTx(
        id: 'txn_1',
        type: TransactionType.expense,
        amountMinor: 25050,
        category: 'Food',
        person: 'Asha',
        place: 'Cafe',
        method: PaymentMethod.upi,
        description: 'lunch',
        tags: const ['work', 'food'],
        occurredAt: at,
        createdAt: at,
        updatedAt: at,
      );
      await repository.insert(transaction);

      final found = await repository.findById('txn_1');
      expect(found, isNotNull);
      expect(found!.id, 'txn_1');
      expect(found.type, TransactionType.expense);
      expect(found.amountMinor, 25050);
      expect(found.category, 'Food');
      expect(found.person, 'Asha');
      expect(found.place, 'Cafe');
      expect(found.method, PaymentMethod.upi);
      expect(found.description, 'lunch');
      expect(found.tags, ['work', 'food']);
      expect(found.occurredAt, at);
      expect(found.createdAt, at);
      expect(found.updatedAt, at);
      expect(found.deletedAt, isNull);
      expect(found.isDeleted, isFalse);
      expect(found.occurredAt.isUtc, isTrue);

      expect(await repository.findById('missing'), isNull);

      final changedAt = DateTime.utc(2026, 2, 4, 9);
      await repository.update(
        found.copyWith(
          type: TransactionType.income,
          amountMinor: 30000,
          category: null,
          person: null,
          place: null,
          method: PaymentMethod.card,
          description: null,
          tags: const ['updated'],
          occurredAt: changedAt,
          updatedAt: changedAt,
        ),
      );
      final updated = await repository.findById('txn_1');
      expect(updated, isNotNull);
      expect(updated!.type, TransactionType.income);
      expect(updated.amountMinor, 30000);
      expect(updated.category, isNull);
      expect(updated.person, isNull);
      expect(updated.place, isNull);
      expect(updated.method, PaymentMethod.card);
      expect(updated.description, isNull);
      expect(updated.tags, ['updated']);
      expect(updated.occurredAt, changedAt);
      expect(updated.updatedAt, changedAt);
    });

    test('soft deletes and restores transactions', () async {
      final at = DateTime.utc(2026, 1, 1, 10);
      await repository.insert(makeTx(id: 'txn_del', occurredAt: at));

      final deletedAt = DateTime.utc(2026, 1, 2, 11);
      await repository.softDelete('txn_del', deletedAt);
      final deleted = await repository.findById('txn_del');
      expect(deleted, isNotNull);
      expect(deleted!.isDeleted, isTrue);
      expect(deleted.deletedAt, deletedAt);
      expect(deleted.updatedAt, deletedAt);
      expect(await repository.list(const TransactionQuery()), isEmpty);
      final withDeleted =
          await repository.list(const TransactionQuery(includeDeleted: true));
      expect(withDeleted, hasLength(1));
      expect(withDeleted.single.id, 'txn_del');

      final restoredAt = DateTime.utc(2026, 1, 3, 12);
      await repository.restore('txn_del', restoredAt);
      final restored = await repository.findById('txn_del');
      expect(restored, isNotNull);
      expect(restored!.isDeleted, isFalse);
      expect(restored.deletedAt, isNull);
      expect(restored.updatedAt, restoredAt);
      expect(await repository.list(const TransactionQuery()), hasLength(1));
    });

    test('filters by date range with inclusive from and exclusive to',
        () async {
      final d1 = DateTime.utc(2026, 1, 1, 10);
      final d2 = DateTime.utc(2026, 1, 1, 11);
      final d3 = DateTime.utc(2026, 1, 1, 12);
      await repository.insert(makeTx(id: 'a', occurredAt: d1));
      await repository.insert(makeTx(id: 'b', occurredAt: d2));
      await repository.insert(makeTx(id: 'c', occurredAt: d3));

      final ranged = await repository.list(
        TransactionQuery(from: d2, to: d3),
      );
      expect(ranged.map((t) => t.id), ['b']);

      final fromOnly =
          await repository.list(TransactionQuery(from: d3));
      expect(fromOnly.map((t) => t.id), ['c']);

      final toOnly = await repository.list(TransactionQuery(to: d2));
      expect(toOnly.map((t) => t.id), ['a']);
    });

    test('orders by occurredAt desc then id desc and applies limit', () async {
      final same = DateTime.utc(2026, 1, 1, 10);
      await repository.insert(makeTx(id: 'a', occurredAt: same));
      await repository.insert(makeTx(id: 'b', occurredAt: same));
      await repository.insert(
        makeTx(id: 'c', occurredAt: DateTime.utc(2026, 1, 1, 11)),
      );

      final all = await repository.list(const TransactionQuery());
      expect(all.map((t) => t.id), ['c', 'b', 'a']);

      final limited = await repository.list(const TransactionQuery(limit: 2));
      expect(limited.map((t) => t.id), ['c', 'b']);

      final defaultLimit =
          await repository.list(const TransactionQuery(limit: 0));
      expect(defaultLimit.map((t) => t.id), ['c', 'b', 'a']);

      final negativeLimit =
          await repository.list(const TransactionQuery(limit: -5));
      expect(negativeLimit.map((t) => t.id), ['c', 'b', 'a']);

      final overMax =
          await repository.list(const TransactionQuery(limit: 1000));
      expect(overMax.map((t) => t.id), ['c', 'b', 'a']);
    });

    test('filters type, category, person, place, method and tag', () async {
      final d1 = DateTime.utc(2026, 1, 1, 10);
      final d2 = DateTime.utc(2026, 1, 2, 10);
      final d3 = DateTime.utc(2026, 1, 3, 10);
      await repository.insert(
        makeTx(
          id: 't1',
          type: TransactionType.income,
          category: 'Food',
          person: 'Asha',
          place: 'Cafe',
          method: PaymentMethod.cash,
          tags: const ['work', 'travel'],
          occurredAt: d1,
        ),
      );
      await repository.insert(
        makeTx(
          id: 't2',
          type: TransactionType.expense,
          category: 'Rent',
          person: 'Ravi',
          place: 'Home',
          method: PaymentMethod.upi,
          tags: const ['home'],
          occurredAt: d2,
        ),
      );
      await repository.insert(
        makeTx(
          id: 't3',
          type: TransactionType.income,
          category: 'Snacks',
          person: 'ASHA',
          place: 'MALL',
          method: PaymentMethod.card,
          tags: const ['work'],
          occurredAt: d3,
        ),
      );

      expect(
        (await repository.list(
                const TransactionQuery(type: TransactionType.income)))
            .map((t) => t.id),
        ['t3', 't1'],
      );
      expect(
        (await repository.list(const TransactionQuery(category: '  food ')))
            .map((t) => t.id),
        ['t1'],
      );
      expect(
        (await repository.list(const TransactionQuery(person: 'asha')))
            .map((t) => t.id),
        ['t3', 't1'],
      );
      expect(
        (await repository.list(const TransactionQuery(place: 'cafe')))
            .map((t) => t.id),
        ['t1'],
      );
      expect(
        (await repository.list(const TransactionQuery(method: PaymentMethod.upi)))
            .map((t) => t.id),
        ['t2'],
      );
      expect(
        (await repository.list(const TransactionQuery(method: PaymentMethod.other)))
            .isEmpty,
        isTrue,
      );
      expect(
        (await repository.list(const TransactionQuery(method: PaymentMethod.unspecified)))
            .isEmpty,
        isTrue,
      );
      expect(
        (await repository.list(const TransactionQuery(tag: 'work')))
            .map((t) => t.id),
        ['t3', 't1'],
      );
      expect(
        (await repository.list(const TransactionQuery(tag: '  '))).isEmpty,
        isTrue,
      );
      expect(
        (await repository.list(
          const TransactionQuery(
            type: TransactionType.expense,
            category: 'food',
          ),
        ))
            .isEmpty,
        isTrue,
      );
    });

    test('calculates summary excluding deleted rows and applying range',
        () async {
      final empty =
          await repository.summary(from: DateTime.utc(2026, 2, 1));
      expect(empty.incomeMinor, 0);
      expect(empty.expenseMinor, 0);
      expect(empty.balanceMinor, 0);
      expect(empty.count, 0);

      final jan1 = DateTime.utc(2026, 1, 1, 0);
      final jan2 = DateTime.utc(2026, 1, 2, 0);
      final jan3 = DateTime.utc(2026, 1, 3, 0);
      final jan4 = DateTime.utc(2026, 1, 4, 0);
      await repository.insert(makeTx(
        id: 'i1',
        type: TransactionType.income,
        amountMinor: 10000,
        occurredAt: jan1,
      ));
      await repository.insert(makeTx(
        id: 'i2',
        type: TransactionType.income,
        amountMinor: 5000,
        occurredAt: jan2,
      ));
      await repository.insert(makeTx(
        id: 'e1',
        type: TransactionType.expense,
        amountMinor: 3000,
        occurredAt: jan1,
      ));
      await repository.insert(makeTx(
        id: 'e2',
        type: TransactionType.expense,
        amountMinor: 2500,
        occurredAt: jan3,
      ));
      await repository.insert(makeTx(
        id: 'e3',
        type: TransactionType.expense,
        amountMinor: 700,
        occurredAt: jan4,
      ));
      await repository.softDelete('e2', DateTime.utc(2026, 1, 5));

      final all = await repository.summary();
      expect(all.incomeMinor, 15000);
      expect(all.expenseMinor, 3700);
      expect(all.balanceMinor, 11300);
      expect(all.count, 4);

      final ranged = await repository.summary(from: jan2, to: jan4);
      expect(ranged.incomeMinor, 5000);
      expect(ranged.expenseMinor, 0);
      expect(ranged.balanceMinor, 5000);
      expect(ranged.count, 1);

      final toPartial = await repository.summary(to: jan4);
      expect(toPartial.incomeMinor, 15000);
      expect(toPartial.expenseMinor, 3000);
      expect(toPartial.balanceMinor, 12000);
      expect(toPartial.count, 3);

      final deletedOnly = await repository.summary(from: jan3, to: jan4);
      expect(deletedOnly.incomeMinor, 0);
      expect(deletedOnly.expenseMinor, 0);
      expect(deletedOnly.balanceMinor, 0);
      expect(deletedOnly.count, 0);
    });
  });
}
