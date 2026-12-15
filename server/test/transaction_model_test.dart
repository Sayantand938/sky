import 'package:sky_server/src/domain/transaction.dart';
import 'package:test/test.dart';

import 'support/transaction_test_support.dart';

void main() {
  group('FinanceTransaction model', () {
    test('toJson exposes expected fields and formatted amounts', () {
      final at = DateTime.utc(2026, 1, 1, 10);
      final tx = makeTx(
        id: 'txn_json',
        type: TransactionType.expense,
        amountMinor: 25050,
        category: 'Food',
        person: 'Asha',
        place: 'Cafe',
        method: PaymentMethod.upi,
        description: 'lunch',
        tags: const ['a'],
        occurredAt: at,
        createdAt: at,
        updatedAt: at,
      );
      final json = tx.toJson();
      expect(json['id'], 'txn_json');
      expect(json['type'], 'expense');
      expect(json['amountMinor'], 25050);
      expect(json['amountDisplay'], '₹250.50');
      expect(json['category'], 'Food');
      expect(json['person'], 'Asha');
      expect(json['place'], 'Cafe');
      expect(json['method'], 'upi');
      expect(json['description'], 'lunch');
      expect(json['tags'], ['a']);
      expect(json['occurredAt'], '2026-01-01T10:00:00.000Z');
      expect(json['createdAt'], '2026-01-01T10:00:00.000Z');
      expect(json['updatedAt'], '2026-01-01T10:00:00.000Z');
      expect(json['deletedAt'], isNull);
      expect(json['isDeleted'], isFalse);

      final deleted = tx.copyWith(deletedAt: DateTime.utc(2026, 1, 2));
      expect(deleted.isDeleted, isTrue);
      expect(deleted.toJson()['deletedAt'], '2026-01-02T00:00:00.000Z');
      expect(deleted.toJson()['isDeleted'], isTrue);
    });

    test('copyWith preserves values and can clear nullable fields', () {
      final at = DateTime.utc(2026, 1, 1, 10);
      final base = makeTx(
        id: 'txn_copy',
        category: 'Food',
        person: 'Asha',
        place: 'Cafe',
        description: 'desc',
        deletedAt: DateTime.utc(2026, 1, 2),
        tags: const ['a'],
        occurredAt: at,
      );
      final same = base.copyWith();
      expect(same.id, base.id);
      expect(same.category, 'Food');
      expect(same.person, 'Asha');
      expect(same.place, 'Cafe');
      expect(same.description, 'desc');
      expect(same.deletedAt, base.deletedAt);
      expect(same.tags, ['a']);

      final cleared = base.copyWith(
        category: null,
        person: null,
        place: null,
        description: null,
        deletedAt: null,
      );
      expect(cleared.category, isNull);
      expect(cleared.person, isNull);
      expect(cleared.place, isNull);
      expect(cleared.description, isNull);
      expect(cleared.deletedAt, isNull);
      expect(cleared.isDeleted, isFalse);
      expect(cleared.tags, ['a']);
    });

    test('summary toJson includes displays', () {
      const summary = TransactionSummary(
        incomeMinor: 15000,
        expenseMinor: 3700,
        balanceMinor: 11300,
        count: 4,
      );
      final json = summary.toJson();
      expect(json['incomeMinor'], 15000);
      expect(json['expenseMinor'], 3700);
      expect(json['balanceMinor'], 11300);
      expect(json['incomeDisplay'], '₹150.00');
      expect(json['expenseDisplay'], '₹37.00');
      expect(json['balanceDisplay'], '₹113.00');
      expect(json['count'], 4);
    });
  });

  group('FinanceRules', () {
    test('formats INR amounts', () {
      expect(FinanceRules.formatInr(25050), '₹250.50');
      expect(FinanceRules.formatInr(0), '₹0.00');
      expect(FinanceRules.formatInr(-500), '-₹5.00');
      expect(FinanceRules.formatInr(5), '₹0.05');
      expect(FinanceRules.formatInr(-1), '-₹0.01');
    });

    test('parses positive integer paise', () {
      expect(FinanceRules.parseAmountMinor(1), 1);
      expect(FinanceRules.parseAmountMinor(25050), 25050);
      expect(
        () => FinanceRules.parseAmountMinor(0),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseAmountMinor(-1),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseAmountMinor(25.5),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseAmountMinor('25050'),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseAmountMinor(true),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseAmountMinor(null),
        throwsA(
          isA<TransactionValidationException>().having(
            (e) => e.message,
            'message',
            contains('paise'),
          ),
        ),
      );
    });

    test('parses type and method', () {
      expect(FinanceRules.parseType('income'), TransactionType.income);
      expect(FinanceRules.parseType(' EXPENSE '), TransactionType.expense);
      expect(
        () => FinanceRules.parseType('transfer'),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseType(null),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseType(1),
        throwsA(isA<TransactionValidationException>()),
      );

      expect(FinanceRules.parseMethod(null), PaymentMethod.unspecified);
      expect(FinanceRules.parseMethod('  '), PaymentMethod.unspecified);
      expect(FinanceRules.parseMethod('CASH'), PaymentMethod.cash);
      expect(FinanceRules.parseMethod('online'), PaymentMethod.online);
      expect(FinanceRules.parseMethod('UpI'), PaymentMethod.upi);
      expect(FinanceRules.parseMethod('card'), PaymentMethod.card);
      expect(FinanceRules.parseMethod('other'), PaymentMethod.other);
      expect(
        FinanceRules.parseMethod('unspecified'),
        PaymentMethod.unspecified,
      );
      expect(
        () => FinanceRules.parseMethod('crypto'),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseMethod(42),
        throwsA(isA<TransactionValidationException>()),
      );
    });

    test('normalizes optional string fields', () {
      expect(FinanceRules.normalizeCategory(null), isNull);
      expect(FinanceRules.normalizeCategory('   '), isNull);
      expect(FinanceRules.normalizeCategory('  Food  '), 'Food');
      expect(
        () => FinanceRules.normalizeCategory('x'.padRight(41, 'x')),
        throwsA(isA<TransactionValidationException>()),
      );

      expect(FinanceRules.normalizePerson(null), isNull);
      expect(FinanceRules.normalizePerson('  '), isNull);
      expect(FinanceRules.normalizePerson('  Asha '), 'Asha');
      expect(
        () => FinanceRules.normalizePerson('x'.padRight(121, 'x')),
        throwsA(isA<TransactionValidationException>()),
      );

      expect(FinanceRules.normalizePlace(null), isNull);
      expect(FinanceRules.normalizePlace('  '), isNull);
      expect(FinanceRules.normalizePlace(' Cafe '), 'Cafe');
      expect(
        () => FinanceRules.normalizePlace('x'.padRight(121, 'x')),
        throwsA(isA<TransactionValidationException>()),
      );

      expect(FinanceRules.normalizeDescription(null), isNull);
      expect(FinanceRules.normalizeDescription('  '), isNull);
      expect(FinanceRules.normalizeDescription('  hello '), 'hello');
      expect(
        () => FinanceRules.normalizeDescription('x'.padRight(2001, 'x')),
        throwsA(isA<TransactionValidationException>()),
      );
    });

    test('normalizes tags', () {
      expect(FinanceRules.normalizeTags(null), isEmpty);
      expect(
        FinanceRules.normalizeTags([' a ', 'b', 'a', 'b ', 'c']),
        ['a', 'b', 'c'],
      );
      expect(
        () => FinanceRules.normalizeTags(['ok', '   ']),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.normalizeTags(['x'.padRight(41, 'x')]),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.normalizeTags(List.generate(21, (i) => 't$i')),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.normalizeTags('not a list'),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.normalizeTags([1]),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        FinanceRules.normalizeTags(
          List.generate(20, (i) => 't$i') + ['t0'],
        ),
        hasLength(20),
      );
    });

    test('parses timestamps as UTC and formats them', () {
      final parsed = FinanceRules.parseTimestamp(
        '2026-01-01T10:00:00+05:00',
        field: 'occurredAt',
      );
      expect(parsed.isUtc, isTrue);
      expect(parsed, DateTime.utc(2026, 1, 1, 5));
      expect(
        FinanceRules.formatTimestamp(
          DateTime.parse('2026-01-01T10:00:00+05:00'),
        ),
        '2026-01-01T05:00:00.000Z',
      );
      expect(
        FinanceRules.parseTimestamp(
          DateTime.parse('2026-01-01T10:00:00+05:00'),
          field: 'occurredAt',
        ),
        DateTime.utc(2026, 1, 1, 5),
      );
      expect(
        () => FinanceRules.parseTimestamp('nope', field: 'from'),
        throwsA(isA<TransactionValidationException>()),
      );
      expect(
        () => FinanceRules.parseTimestamp(123, field: 'from'),
        throwsA(isA<TransactionValidationException>()),
      );
    });

    test('generates unique transaction ids', () {
      final now = DateTime.utc(2026, 1, 1, 10);
      final a = FinanceRules.generateId(now);
      final b = FinanceRules.generateId(now);
      expect(a, matches(RegExp(r'^txn_[0-9a-z]+_[0-9a-f]+$')));
      expect(b, matches(RegExp(r'^txn_[0-9a-z]+_[0-9a-f]+$')));
      expect(a, isNot(b));
    });
  });
}
