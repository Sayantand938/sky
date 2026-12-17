import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Loads the web-oracle rects recorded by querying live `[data-k]` landmarks.
Map<String, Map<String, Rect>> readWebRects(String screen) {
  final raw = jsonDecode(
    File('test/parity/web_rects.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final section = raw[screen] as Map<String, dynamic>;
  return {
    for (final entry in section.entries)
      entry.key: {
        for (final landmark in (entry.value as Map<String, dynamic>).entries)
          landmark.key: Rect.fromLTWH(
            ((landmark.value as List)[0] as num).toDouble(),
            ((landmark.value as List)[1] as num).toDouble(),
            ((landmark.value as List)[2] as num).toDouble(),
            ((landmark.value as List)[3] as num).toDouble(),
          ),
      },
  };
}

Size viewportSize(String label) {
  final parts = label.split('x').map(double.parse).toList();
  return Size(parts[0], parts[1]);
}

/// Compares every landmark on [expected] with the Flutter rect found by
/// `ValueKey(name)`; returns a list of misses over [tolerance] pixels.
List<String> compareLandmarks(
  WidgetTester tester,
  Map<String, Rect> expected, {
  double tolerance = 1.0,
}) {
  final failures = <String>[];
  for (final entry in expected.entries) {
    final finder = find.byKey(ValueKey(entry.key));
    if (finder.evaluate().isEmpty) {
      failures.add('${entry.key}: missing widget');
      continue;
    }
    final actual = tester.getRect(finder.first);
    final web = entry.value;
    final deltas = [
      (actual.left - web.left).abs(),
      (actual.top - web.top).abs(),
      (actual.width - web.width).abs(),
      (actual.height - web.height).abs(),
    ];
    if (deltas.any((delta) => delta > tolerance)) {
      failures.add(
        '${entry.key}: actual $actual vs web $web '
        '(deltas ${deltas.map((d) => d.toStringAsFixed(3)).join(', ')})',
      );
    }
  }
  return failures;
}
