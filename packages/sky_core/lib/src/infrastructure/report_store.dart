import 'dart:io';

/// HTML report files Sky can send in chat — `reports/` at the project
/// root (gitignored, like `memory/`).
///
/// Sky writes a self-contained one-page HTML report through the
/// `write_report_file` tool; the app renders it as a file card in the
/// chat and opens it in the default browser on demand (xdg-open on
/// Linux). This store is the only writer and the only opener
/// (infrastructure layer, AGENTS.md rule 1).
///
/// Safety: filenames are slugified to `[a-z0-9-].html` so path
/// traversal is impossible, and the HTML is sanitized on write —
/// script/iframe/object/embed/link/meta tags, `on*` event handlers
/// and `javascript:` URLs are stripped. The sanitizer is best-effort
/// (regex-based, not a full HTML parser): it exists because report
/// content is model-generated and data around her could attempt
/// prompt injection; it is not a guarantee against every HTML trick.
class ReportStore {
  ReportStore(this.dir);

  /// The reports directory (the Sky app uses `reports/` at the
  /// project root, resolved against the working directory).
  final Directory dir;

  /// Filename → safe report file name: lowercase, `.html` enforced,
  /// everything outside `[a-z0-9-]` collapsed to `-`.
  /// "../../etc/passwd.html" → "etc-passwd.html". Throws
  /// [ArgumentError] when nothing usable remains.
  static String slug(String filename) {
    var name = filename.trim().toLowerCase();
    name = name.replaceAll(RegExp(r'\.html?$'), '');
    final slug = name
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+'), '')
        .replaceAll(RegExp(r'-+$'), '');
    if (slug.isEmpty) {
      throw ArgumentError('filename must contain letters or digits');
    }
    return '$slug.html';
  }

  /// Strips active content from model-generated HTML (see class doc).
  static String sanitize(String html) => html
      .replaceAll(
        RegExp(r'<script\b[^>]*>[\s\S]*?</script\s*>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'<script\b[^>]*/?>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(
          r'<(iframe|object|embed|link|base)\b[^>]*>?',
          caseSensitive: false,
        ),
        '',
      )
      // Only refresh/redirect metas — <meta charset> must survive or
      // the ₹ symbols render as mojibake in the browser.
      .replaceAll(
        RegExp(r'<meta\b[^>]*http-equiv[^>]*>?', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(
          r'''\son[a-z]+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'javascript\s*:', caseSensitive: false), '');

  /// Writes a report and returns the file. The filename is slugified
  /// ([slug]) and the HTML sanitized ([sanitize]).
  Future<File> write(String filename, String html) async {
    final name = slug(filename);
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsString(sanitize(html));
    return file;
  }

  /// The report file for [filename], or null when missing. Throws
  /// [ArgumentError] for unusable names.
  Future<File?> resolve(String filename) async {
    final file =
        File('${dir.path}${Platform.pathSeparator}${slug(filename)}');
    return await file.exists() ? file : null;
  }

  /// Opens a report in the default browser (xdg-open, Linux only).
  /// Returns null on success, an error message otherwise.
  Future<String?> open(String filename) async {
    if (!Platform.isLinux) {
      return 'opening reports is only supported on Linux desktop';
    }
    final File? file;
    try {
      file = await resolve(filename);
    } on ArgumentError catch (e) {
      return e.message;
    }
    if (file == null) return 'no report named "${slug(filename)}"';
    final result = await Process.run('xdg-open', [file.path]);
    if (result.exitCode != 0) {
      return 'could not open ${file.uri.pathSegments.last}: '
          '${result.stderr}';
    }
    return null;
  }
}
