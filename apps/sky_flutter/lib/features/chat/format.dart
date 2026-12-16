import 'package:sky_core/sky_core.dart';

/// Port of web `format.ts`:
/// `new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' })`.
///
/// The web formatter renders the local wall-clock time in the device locale
/// (12-hour with AM/PM in the app's default en-US locale, matching
/// MaterialLocalizations).
String formatMessageTime(DateTime createdAt) {
  final local = createdAt.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

String messageCountLabel(int total) =>
    total == 1 ? '1 message' : '$total messages';

String messageAuthorLabel(MessageRole role) =>
    role == MessageRole.bot ? 'Sky' : 'You';
