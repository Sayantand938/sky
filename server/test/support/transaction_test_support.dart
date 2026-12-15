import 'package:sky_server/src/domain/transaction.dart';

FinanceTransaction makeTx({
  required String id,
  TransactionType type = TransactionType.expense,
  int amountMinor = 1000,
  String? category,
  String? person,
  String? place,
  PaymentMethod method = PaymentMethod.unspecified,
  String? description,
  List<String> tags = const [],
  DateTime? occurredAt,
  DateTime? deletedAt,
  DateTime? createdAt,
  DateTime? updatedAt,
}) {
  final at = occurredAt ?? DateTime.utc(2026, 1, 1, 12);
  return FinanceTransaction(
    id: id,
    type: type,
    amountMinor: amountMinor,
    category: category,
    person: person,
    place: place,
    method: method,
    description: description,
    tags: tags,
    occurredAt: at,
    deletedAt: deletedAt,
    createdAt: createdAt ?? at,
    updatedAt: updatedAt ?? at,
  );
}
