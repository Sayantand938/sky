import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';
import '../domain/document_catalog.dart';

part 'document_tool.dart';

const Set<String> _allowedExtensions = {
  'md',
  'markdown',
  'txt',
  'rst',
  'tsv',
  'csv',
  'json',
  'yaml',
  'yml',
  'log',
  'pdf',
};

class DocumentTools implements DocumentCatalog {
  DocumentTools({
    required String root,
    this.maxReadChars = AppConfig.documentMaxReadChars,
  })  : root = Directory(root).absolute.path,
        assert(maxReadChars > 0);

  final String root;
  final int maxReadChars;

  List<AssistantTool> get tools => [DocumentsTool(this)];

  @override
  Future<List<String>> listPaths({int limit = 1000}) async {
    final entries = await _listEntries();
    return [
      for (final entry in entries.take(limit < 0 ? 0 : limit))
        entry['path'] as String,
    ];
  }

  String? _validatePath(String raw) {
    if (raw.isEmpty || raw.length > AppConfig.documentMaxPathLength) {
      return 'Invalid document path.';
    }
    if (raw.startsWith('/') || raw.contains('\\') || raw.contains('\x00')) {
      return 'Document paths must be relative to the documents folder.';
    }
    final segments = raw.split('/');
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        return 'Document paths may not contain empty, "." or ".." segments.';
      }
    }
    if (!_allowedExtensions.contains(_extensionOf(raw))) {
      return 'Unsupported document type. Supported: '
          '${_allowedExtensions.join(', ')}.';
    }
    return null;
  }

  String _extensionOf(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  String? _rootOrError() {
    final dir = Directory(root);
    if (!dir.existsSync()) return null;
    try {
      return dir.resolveSymbolicLinksSync();
    } on FileSystemException {
      return null;
    }
  }

  Future<File?> _resolveFile(String raw, List<String> errors) async {
    final validation = _validatePath(raw);
    if (validation != null) {
      errors.add(validation);
      return null;
    }
    final resolvedRoot = _rootOrError();
    if (resolvedRoot == null) {
      errors.add('The documents folder does not exist yet.');
      return null;
    }
    final candidatePath = '$resolvedRoot/$raw';
    if (FileSystemEntity.isLinkSync(candidatePath)) {
      errors.add('Symbolic links are not readable documents.');
      return null;
    }
    final file = File(candidatePath);
    if (!file.existsSync()) {
      errors.add('Document not found: $raw');
      return null;
    }
    try {
      final canonical = file.resolveSymbolicLinksSync();
      if (!canonical.startsWith('$resolvedRoot/')) {
        errors.add('Document path escapes the documents folder.');
        return null;
      }
      if (canonical != candidatePath) {
        errors.add('Symbolic links are not readable documents.');
        return null;
      }
    } on FileSystemException {
      errors.add('Document not found: $raw');
      return null;
    }
    final size = file.lengthSync();
    if (size > AppConfig.documentMaxFileBytes) {
      errors.add('Document is too large to read (limit $AppConfig.documentMaxFileBytes bytes).');
      return null;
    }
    return file;
  }

  Future<String> _extractText(File file, String extension) async {
    if (extension != 'pdf') return file.readAsString();
    try {
      final result = await Process.run(
        'pdftotext',
        ['-layout', file.path, '-'],
      ).timeout(AppConfig.documentPdfTimeout);
      if (result.exitCode != 0) {
        final stderrText = (result.stderr as String).trim();
        throw StateError(
          stderrText.isEmpty ? 'Could not extract PDF text.' : stderrText,
        );
      }
      return result.stdout as String;
    } on TimeoutException {
      throw StateError('Timed out extracting PDF text.');
    } on ProcessException {
      throw StateError('pdftotext is not installed on the server.');
    }
  }

  Future<List<Map<String, Object?>>> _listEntries() async {
    final resolvedRoot = _rootOrError();
    if (resolvedRoot == null) return [];
    final results = <Map<String, Object?>>[];
    final pending = <String>[''];
    while (pending.isNotEmpty && results.length < AppConfig.documentMaxListed) {
      final relativeDir = pending.removeLast();
      final dirPath =
          relativeDir.isEmpty ? resolvedRoot : '$resolvedRoot/$relativeDir';
      final dir = Directory(dirPath);
      if (!dir.existsSync()) continue;
      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } on FileSystemException {
        continue;
      }
      entries.sort((a, b) => a.path.compareTo(b.path));
      for (final entry in entries) {
        if (results.length >= AppConfig.documentMaxListed) break;
        if (entry is Link) continue;
        final name = entry.path.split('/').last;
        if (name.startsWith('.')) continue;
        final relative = relativeDir.isEmpty ? name : '$relativeDir/$name';
        if (entry is Directory) {
          pending.add(relative);
        } else if (entry is File) {
          if (!_allowedExtensions.contains(_extensionOf(relative))) continue;
          final size = entry.lengthSync();
          if (size > AppConfig.documentMaxFileBytes) continue;
          results.add({'path': relative, 'size': size});
        }
      }
    }
    results.sort((a, b) => (a['path'] as String).compareTo(b['path'] as String));
    return results;
  }

  Future<String> _list() async {
    final entries = await _listEntries();
    return jsonEncode({
      'documents': entries,
      'count': entries.length,
      'truncated': entries.length >= AppConfig.documentMaxListed,
    });
  }

  Future<String> _read(Map<String, Object?> arguments) async {
    final path = arguments['path'];
    if (path is! String || path.trim().isEmpty) {
      return jsonEncode({'error': 'Provide a document path.'});
    }
    final errors = <String>[];
    final file = await _resolveFile(path.trim(), errors);
    if (file == null) return jsonEncode({'error': errors.first});
    final String text;
    try {
      text = await _extractText(file, _extensionOf(path.trim()));
    } on StateError catch (error) {
      return jsonEncode({'error': error.message});
    } on FileSystemException {
      return jsonEncode({'error': 'Could not read the document.'});
    }
    final total = text.length;
    var offset = _intArgument(arguments['offset']) ?? 0;
    if (offset < 0) offset = 0;
    if (offset > total) offset = total;
    var maxChars =
        _intArgument(arguments['maxChars']) ?? maxReadChars;
    if (maxChars <= 0) maxChars = maxReadChars;
    if (maxChars > maxReadChars) maxChars = maxReadChars;
    final end = offset + maxChars < total ? offset + maxChars : total;
    final content = text.substring(offset, end);
    final truncated = end < total;
    return jsonEncode({
      'path': path.trim(),
      'content': content,
      'offset': offset,
      'totalChars': total,
      'truncated': truncated,
      if (truncated) 'nextOffset': end,
    });
  }

  Future<String> _search(Map<String, Object?> arguments) async {
    final query = arguments['query'];
    if (query is! String || query.trim().isEmpty) {
      return jsonEncode({'error': 'Provide a non-empty search query.'});
    }
    final trimmed = query.trim();
    final needle = trimmed.toLowerCase();
    var limit = _intArgument(arguments['limit']) ?? AppConfig.documentMaxSearchResults;
    if (limit <= 0) limit = AppConfig.documentMaxSearchResults;
    if (limit > AppConfig.documentMaxSearchLimit) {
      limit = AppConfig.documentMaxSearchLimit;
    }
    final entries = await _listEntries();
    final matches = <Map<String, Object?>>[];
    var truncated = false;
    for (final entry in entries) {
      if (matches.length >= limit) {
        truncated = true;
        break;
      }
      final path = entry['path'] as String;
      final errors = <String>[];
      final file = await _resolveFile(path, errors);
      if (file == null) continue;
      String text;
      try {
        text = await _extractText(file, _extensionOf(path));
      } on Object {
        continue;
      }
      final lines = const LineSplitter().convert(text);
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final index = line.toLowerCase().indexOf(needle);
        if (index < 0) continue;
        if (matches.length >= limit) {
          truncated = true;
          break;
        }
        const context = 80;
        final start = index - context < 0 ? 0 : index - context;
        final end = index + trimmed.length + context > line.length
            ? line.length
            : index + trimmed.length + context;
        var snippet = line.substring(start, end).trim();
        if (start > 0) snippet = '…$snippet';
        if (end < line.length) snippet = '$snippet…';
        matches.add({
          'path': path,
          'line': i + 1,
          'snippet': snippet,
        });
      }
    }
    return jsonEncode({
      'query': trimmed,
      'matches': matches,
      'truncated': truncated,
    });
  }

  int? _intArgument(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
