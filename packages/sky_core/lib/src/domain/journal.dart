/// Journal domain types — pure Dart (AGENTS.md rule 1): the
/// immutable records behind Sky's journal, moved out of the store
/// so domain code never imports infrastructure.
library;
/// One journal entry — the JSON record behind the day-wise views.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.date,
    required this.time,
    required this.author,
    required this.text,
    required this.tags,
    required this.createdAt,
  });

  final int id;

  /// `YYYY-MM-DD` — the day the entry belongs to. Future dates are
  /// schedules.
  final String date;

  /// `HH:MM` local.
  final String time;

  /// `sky` or `me` (see JournalStore.authorSky/authorMe).
  final String author;

  final String text;

  /// Searchable labels, e.g. `['marriage', 'food']`.
  final List<String> tags;

  final DateTime createdAt;

  /// Null leaves every field unchanged.
  JournalEntry copyWith({
    String? date,
    String? time,
    String? author,
    String? text,
    List<String>? tags,
  }) => JournalEntry(
    id: id,
    date: date ?? this.date,
    time: time ?? this.time,
    author: author ?? this.author,
    text: text ?? this.text,
    tags: tags ?? this.tags,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'time': time,
    'author': author,
    'text': text,
    'tags': tags,
    'createdAt': createdAt.toIso8601String(),
  };

  static JournalEntry fromJson(Map<String, dynamic> json) =>
      JournalEntry(
        id: json['id'] as int,
        date: json['date'] as String,
        time: json['time'] as String,
        author: json['author'] as String,
        text: json['text'] as String,
        tags: (json['tags'] as List? ?? [])
            .whereType<String>()
            .toList(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// One day with journal entries, as listed by JournalStore.listDays.
class JournalDay {
  const JournalDay({
    required this.day,
    required this.preview,
    this.authors = const [],
  });

  /// `YYYY-MM-DD`.
  final String day;

  /// One-line preview of the day's first entry.
  final String preview;

  /// Display names of the day's entry authors (e.g. `['Me', 'Sky']`).
  final List<String> authors;
}
