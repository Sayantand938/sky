import 'dart:io';

/// Sky's private notebook — her own scratchpad
/// (`memory/notebook.md`).
///
/// The user has explicitly made this space hers alone: they will
/// never open it, and no one but Sky ever touches it. She can keep
/// secrets, private thoughts, scratch work, reminders to herself —
/// anything — and use it however she likes.
///
/// Unlike the people-memory files, the notebook is NOT injected
/// into her context every turn and does not appear in the memory
/// index (MemoryStore hides the `notebook` slug): she reads it on
/// demand through her own tools (read_notebook / write_notebook).
/// The memory tools cannot save, patch or delete it (protected
/// slug). App-maintained: this store is the only writer
/// (infrastructure layer, AGENTS.md rule 1).
class NotebookStore {
  NotebookStore(this.file);

  /// The notebook file (the Sky app uses `memory/notebook.md`).
  final File file;

  /// File name — the `notebook` slug is protected and hidden in
  /// MemoryStore.
  static const String fileName = 'notebook.md';

  /// The current content, or an empty string when the notebook does
  /// not exist yet.
  Future<String> read() async {
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  /// Overwrites the whole notebook with [content].
  Future<void> overwrite(String content) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  /// Appends [text] to the notebook, creating it when needed.
  Future<void> append(String text) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(text, mode: FileMode.append);
  }
}
