import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Copies an older-version file to `<path>.v<old>.bak` before it is upgraded.
File? backupBeforeUpgrade(File file, int schemaVersion) {
  if (!file.existsSync() || file.lengthSync() == 0) return null;
  final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  final int old;
  try {
    old = db.select('PRAGMA user_version').single.columnAt(0) as int;
  } finally {
    db.close();
  }
  if (old <= 0 || old >= schemaVersion) return null;
  final backup = File('${file.path}.v$old.bak');
  return backup.existsSync() ? null : file.copySync(backup.path);
}
