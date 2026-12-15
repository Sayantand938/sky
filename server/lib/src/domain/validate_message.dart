class MessageLimits {
  static const int idMaxLength = 128;
  static const int textMaxLength = 2000;

  static Map<String, Object?> toJson() => {
        'idMaxLength': idMaxLength,
        'textMaxLength': textMaxLength,
      };
}

typedef ValidationError = ({String message, String field});

ValidationError? validateMessageId(String id) {
  if (id.isEmpty) return (message: 'Id is required.', field: 'id');
  if (id.length > MessageLimits.idMaxLength || id.trim() != id) {
    return (
      message:
          'Id must be trimmed text of ${MessageLimits.idMaxLength} characters or fewer.',
      field: 'id',
    );
  }
  return null;
}

ValidationError? validateMessageText(String text) {
  if (text.isEmpty) return (message: 'Message is required.', field: 'text');
  if (text.length > MessageLimits.textMaxLength) {
    return (
      message:
          'Message must be ${MessageLimits.textMaxLength} characters or fewer.',
      field: 'text',
    );
  }
  return null;
}
