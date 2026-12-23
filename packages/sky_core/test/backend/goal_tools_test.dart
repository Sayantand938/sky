import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('goals', () {
    late Directory temp;
    late File goalFile;
    late File timeFile;
    late File financeFile;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_goals_test');
      goalFile = File('${temp.path}/goals.json');
      timeFile = File('${temp.path}/time_entries.json');
      financeFile = File('${temp.path}/finance_entries.json');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    MistralSkyBackend makeBackend(http.Client client) =>
        MistralSkyBackend(
          apiKey: key,
          client: client,
          goals: GoalStore(goalFile),
          timeEntries: TimeEntryStore(timeFile),
          financeEntries: FinanceEntryStore(financeFile),
        );

    test('add_goal and list_goals drive the goal list', () async {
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
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_goal', {
              'title': 'Food budget',
              'kind': 'spending_limit',
              'category': 'food',
              'period': 'month',
              'target': 10000,
            });
          case 2:
            return toolResponse('call-list', 'list_goals', {});
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Goal set.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });

      final reply = await makeBackend(client).replyTo([
        msg(1, MessageAuthor.me, 'budget 10k for food this month'),
      ]);

      expect(reply, 'Goal set.');
      expect(toolResults, contains('Added goal #1: Food budget'));
      expect(
        toolResults.any((r) => r.contains('#1 Food budget')),
        isTrue,
      );
      final goals = await GoalStore(goalFile).loadAll();
      expect(goals.length, 1);
      expect(goals.first.kind, 'spending_limit');
      expect(goals.first.target, 10000);
    });

    test('check_goals computes progress from the tracked data', () async {
      // Seed: 9,500 ₹ of food expenses this month against a 10,000 ₹
      // limit → WARNING (95%).
      final finance = FinanceEntryStore(financeFile);
      await finance.add(
        type: 'expense',
        amount: 9500,
        category: 'food',
        date: DateTime.now(),
      );
      final goals = GoalStore(goalFile);
      await goals.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );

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
          return toolResponse('call-check', 'check_goals', {});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Careful with food spending.',
                },
              },
            ],
          }),
          200,
        );
      });

      final reply = await makeBackend(client).replyTo([
        msg(1, MessageAuthor.me, 'how am I doing on my goals?'),
      ]);

      expect(reply, 'Careful with food spending.');
      final checked = toolResults.firstWhere(
        (r) => r.contains('Food budget'),
      );
      expect(checked, contains('₹9500 of ₹10000 (95%)'));
      expect(checked, contains('WARNING'));
    });

    test('delete_goal is confirmation-gated', () async {
      final goals = GoalStore(goalFile);
      await goals.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );

      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1 || round == 3) {
          return toolResponse('call-del', 'delete_goal', {'id': 1});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': round == 2
                      ? 'Should I delete the goal? This cannot be undone.'
                      : 'Deleted.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = makeBackend(client);

      // Run 1: blocked, she asks.
      final ask = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete my food goal'),
      ]);
      expect(ask, contains('Should I delete'));
      expect((await goals.loadAll()).length, 1); // NOT deleted
      final blocked = capturedMessages.last as Map<String, dynamic>;
      expect(blocked['role'], 'tool');
      expect(blocked['content'], contains('BLOCKED'));

      // Run 2: user confirms — now it executes.
      final done = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete my food goal'),
        msg(2, MessageAuthor.sky, ask),
        msg(3, MessageAuthor.me, 'yes'),
      ]);
      expect(done, 'Deleted.');
      expect(await goals.loadAll(), isEmpty);
    });

    test('system prompt describes goals and her agents.md manual',
        () async {
      late String systemPrompt;
      final memoryDir =
          await Directory.systemTemp.createTemp('backend_goals_prompt');
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        systemPrompt =
            (body['messages'] as List)[0]['content'] as String;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'hi',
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
        memory: MemoryStore(memoryDir),
        goals: GoalStore(goalFile),
        timeEntries: TimeEntryStore(timeFile),
        financeEntries: FinanceEntryStore(financeFile),
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'hi')]);

      expect(systemPrompt, contains('Goals & budgets'));
      expect(systemPrompt, contains('check_goals'));
      expect(systemPrompt, contains('agents.md is different'));
      expect(systemPrompt, contains('delete_goal'));
      await memoryDir.delete(recursive: true);
    });
  });
}
