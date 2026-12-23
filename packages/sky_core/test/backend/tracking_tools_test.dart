import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('tracking', () {
    late Directory temp;
    late TimeEntryStore timeStore;
    late FinanceEntryStore financeStore;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_tracking_test');
      timeStore = TimeEntryStore(File('${temp.path}/time_entries.json'));
      financeStore = FinanceEntryStore(
        File('${temp.path}/finance_entries.json'),
      );
    });

    tearDown(() async => temp.delete(recursive: true));

    String today() => Periods.dayKey(DateTime.now());

    http.Response finalText(String text) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': text},
          },
        ],
      }),
      200,
    );

    List<String> collectToolResults(Map<String, dynamic> body) {
      final results = <String>[];
      for (final m in body['messages'] as List) {
        if (m is Map<String, dynamic> && m['role'] == 'tool') {
          results.add(m['content'] as String);
        }
      }
      return results;
    }

    test('time tools start, stop and summarize a timer', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-start', 'add_time_entry', {
              'category': 'flutter',
              'tags': ['sky-app'],
            });
          case 2:
            return toolResponse('call-stop', 'stop_time_entry', {});
          case 3:
            return toolResponse('call-sum', 'time_summary', {
              'from': today(),
              'to': today(),
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'track my time'),
      ]);

      expect(reply, 'Done.');
      expect(toolResults, contains('Started timer #1: flutter (running)'));
      expect(
        toolResults.any((r) => r.startsWith('Stopped timer #1: flutter')),
        isTrue,
      );
      expect(
        toolResults.any((r) => r.contains('flutter') && r.contains('Total:')),
        isTrue,
      );

      final entries = await timeStore.loadAll();
      expect(entries.length, 1);
      expect(entries.first.running, isFalse);
      expect(entries.first.tags, ['sky-app']);
    });

    test('finance tools log entries and summarize totals', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-e', 'add_finance_entry', {
              'type': 'expense',
              'amount': 450,
              'category': 'food',
            });
          case 2:
            return toolResponse('call-i', 'add_finance_entry', {
              'type': 'income',
              'amount': 5000,
              'category': 'salary',
            });
          case 3:
            return toolResponse('call-sum', 'finance_summary', {
              'from': today(),
              'to': today(),
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        financeEntries: financeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'log my money'),
      ]);

      expect(reply, 'Done.');
      expect(toolResults, contains('Added expense #1: 450.00 INR (food)'));
      expect(toolResults, contains('Added income #2: 5000.00 INR (salary)'));
      final summary = toolResults.firstWhere((r) => r.contains('net'));
      expect(summary, contains('income 5000.00'));
      expect(summary, contains('expenses 450.00'));
      expect(summary, contains('net +4550.00'));
      expect(summary, contains('- food: 450.00'));
    });

    test('a stop before start comes back as an error string', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        if (round == 1) {
          return toolResponse('call-add', 'add_time_entry', {
            'category': 'flutter',
            'start': '2026-12-23T10:00:00',
            'stop': '2026-12-23T09:00:00',
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'log time'),
      ]);

      expect(reply, 'Okay.');
      expect(toolResults, contains('Error: stop must be after start'));
    });

    test('summary tools pass group_by and filters through', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_time_entry', {
              'category': 'flutter',
              'tags': ['sky-app'],
              'start': '${today()}T09:00:00',
              'stop': '${today()}T10:00:00',
            });
          case 2:
            return toolResponse('call-sum', 'time_summary', {
              'from': today(),
              'to': today(),
              'group_by': 'day',
              'tag': 'sky-app',
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'summarize'),
      ]);

      expect(reply, 'Done.');
      final summary = toolResults.firstWhere((r) => r.contains('Total:'));
      expect(summary, contains('(by day)'));
      expect(summary, contains(today()));
      expect(summary, contains('1h 00m'));
    });

    test('list tools reject a lone from or to', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        if (round == 1) {
          return toolResponse('call-list', 'list_time_entries', {
            'from': today(),
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'list'),
      ]);

      expect(reply, 'Okay.');
      expect(
        toolResults,
        contains('Error: from and to must be given together'),
      );
    });
  });
}
