/// A refusal raised on purpose by a service. Anything else thrown is a bug.
class ApiFailure implements Exception {
  const ApiFailure(this.statusCode, this.message, [this.field]);
  final int statusCode;
  final String message;
  final String? field;

  Map<String, Object?> toJson() =>
      {'error': message, if (field != null) 'field': field};
}
