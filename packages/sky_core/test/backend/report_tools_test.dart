import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('reports', () {
    late Directory temp;
    late Directory reportsDir;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_reports_test');
      reportsDir = Directory('${temp.path}/reports');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('write_report_file writes a sanitized file and returns the marker',
        () async {
      var round = 0;
      final toolResults = <String>[];
      late String systemPrompt;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) {
          systemPrompt =
              (body['messages'] as List)[0]['content'] as String;
        }
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-report', 'write_report_file', {
            'filename': 'december-money.html',
            'html': '<html><body onload="evil()">'
                '<script>alert(1)</script>'
                '<h1>Report</h1></body></html>',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'here you go [[report:december-money.html]]',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        reports: ReportStore(reportsDir),
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'send me an html report'),
      ]);

      expect(reply, contains('[[report:december-money.html]]'));
      final result = toolResults.firstWhere((r) => r.contains('Wrote'));
      expect(result, contains('reports/december-money.html'));
      expect(result, contains('[[report:december-money.html]]'));
      // The file exists on disk, sanitized.
      final file = File('${reportsDir.path}/december-money.html');
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();
      expect(content.contains('<script'), isFalse);
      expect(content.contains('onload'), isFalse);
      expect(content, contains('<h1>Report</h1>'));
      // The prompt teaches the marker convention and the report style.
      expect(systemPrompt, contains('HTML reports'));
      expect(systemPrompt, contains('[[report:filename.html]]'));
      expect(systemPrompt, contains('minimalist'));
      expect(systemPrompt, contains('JetBrains Mono'));
      expect(systemPrompt, contains('inline SVG'));
    });

    test('write_report_file validates its arguments', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-bad', 'write_report_file', {
            'filename': '',
            'html': '<p>x</p>',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'ok',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        reports: ReportStore(reportsDir),
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'report')]);

      expect(toolResults, contains('Error: filename is required'));
    });
  });
}
