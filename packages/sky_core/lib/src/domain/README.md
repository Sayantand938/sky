# domain/

Immutable domain types — pure Dart, no flutter, no dart:ui, no
dart:io (AGENTS.md rule 1).

- Types are immutable; use `copyWith`-style methods for updates.
- No behavior that belongs to a use case — that goes in
  `application/`.
- `chat_message.dart` is the chat feature's domain type.
