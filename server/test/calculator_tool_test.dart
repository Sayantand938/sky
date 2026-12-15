import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/config.dart';
import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/infrastructure/calculator_tool.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

class _StubTool implements AssistantTool {
  @override
  String get name => 'echo';

  @override
  String get description => 'Echo text';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
        },
      };

  @override
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'echo': arguments['text']});
}

void main() {
  const tool = CalculatorTool();

  Future<Map<String, Object?>> call(
    Object? expression, {
    Object? precision,
  }) async {
    final raw = await tool.call({
      'expression': expression,
      if (precision != null) 'precision': precision,
    });
    return jsonDecode(raw) as Map<String, Object?>;
  }

  test('evaluates arithmetic with precedence and parentheses', () async {
    expect((await call('2 + 3 * 4'))['value'], 14);
    expect((await call('(2 + 3) * 4'))['value'], 20);
    expect((await call('-5 + 2.5'))['value'], -2.5);
    expect((await call('2 * -3 + +4'))['value'], -2);
    expect((await call('--5'))['value'], 5);
    expect((await call('8 / 4 / 2'))['value'], 1);
    expect((await call('10 - 3 - 2'))['value'], 5);
    expect((await call('1.5e2 / .5'))['value'], 300);
    expect((await call('min(3, 1.5, 2)'))['value'], 1.5);
    expect((await call('MAX(3, 1.5, 2)'))['value'], 3);
    expect((await call('abs(-4.25)'))['value'], 4.25);
  });

  test('supports precision and round()', () async {
    final percent = await call('1875 / 4785 * 100', precision: 2);
    expect(percent['expression'], '1875 / 4785 * 100');
    expect(percent['value'], closeTo(39.18495, 0.00001));
    expect(percent['rounded'], 39.18);
    expect(percent['formatted'], '39.18');
    expect(
      (await call('round(1875 / 4785 * 100, 2)'))['value'],
      39.18,
    );
    expect((await call('round(2.5)'))['value'], 3);
    expect((await call('round(-2.5)'))['value'], -3);
    expect((await call('1 / 3', precision: 4))['rounded'], 0.3333);
    expect((await call('2 + 2'))['rounded'], isNull);
    final whole = await call('2 + 2', precision: 2);
    expect(whole['rounded'], 4);
    expect(whole['formatted'], '4.00');
    final negativeZero = await call('-0.001', precision: 2);
    expect(negativeZero['rounded'], 0);
    expect(negativeZero['formatted'], '0.00');
    expect((await call('round(1e21)'))['value'], 1e21);
    expect((await call('1e21', precision: 0))['rounded'], 1e21);
    expect((await call('round(9007199254740993)'))['value'], 9007199254740993);
  });

  test('errors on signed 64-bit integer overflow instead of wrapping', () async {
    expect(
      (await call('9223372036854775807 + 1'))['error'],
      contains('too large'),
    );
    expect(
      (await call('9223372036854775807 * 2'))['error'],
      contains('too large'),
    );
    expect(
      (await call('-9223372036854775807 - 2'))['error'],
      contains('too large'),
    );
    expect(
      (await call('-(-9223372036854775807 - 1)'))['error'],
      contains('too large'),
    );
    expect(
      (await call('abs(-9223372036854775807 - 1)'))['error'],
      contains('too large'),
    );
  });

  test('validates precision and expression shape', () async {
    expect((await call('2 + 2', precision: -1))['error'], contains('precision'));
    expect((await call('2 + 2', precision: 1.5))['error'], contains('precision'));
    expect((await call('2 + 2', precision: 13))['error'], contains('precision'));
    expect(
      (await call('2 + 2', precision: '${AppConfig.calculatorMaxPrecision}'))
          ['formatted'],
      '4.${'0' * AppConfig.calculatorMaxPrecision}',
    );
    expect((await call(123))['error'], contains('non-empty'));
    expect((await call('   '))['error'], contains('non-empty'));
    expect((await call('1${'0' * 500}'))['error'], contains('too long'));
    final maxLength = List.filled(250, '1').join('+');
    expect(maxLength.length, 499);
    expect((await call(maxLength))['value'], 250);
  });

  test('returns helpful JSON errors', () async {
    expect((await call(''))['error'], contains('non-empty'));
    expect((await call('1 / 0'))['error'], contains('Division by zero'));
    expect(
      (await call('1 / (2 - 2)'))['error'],
      contains('Division by zero'),
    );
    expect((await call('2 +'))['error'], contains('Unexpected'));
    expect((await call('(2 + 3'))['error'], contains('Missing closing'));
    expect((await call('2 + 3)'))['error'], contains('Unexpected token'));
    expect((await call('2(3)'))['error'], contains('Unexpected token'));
    expect((await call('1 + * 2'))['error'], contains('Unexpected character'));
    expect((await call('1e999'))['error'], contains('not finite'));
    expect((await call('foo(2)'))['error'], contains('Unknown function'));
    expect((await call('abs()'))['error'], contains('abs expects one'));
    expect(
      (await call('min(1)'))['error'],
      contains('min expects at least'),
    );
    expect((await call('round(2.5, 1.5)'))['error'], contains('integer'));
    expect((await call('round(2, 13)'))['error'], contains('round digits'));
    expect((await call('round(2, -1)'))['error'], contains('round digits'));
    expect(
      (await call('${'(' * 33}1${')' * 33}'))['error'],
      contains('nested too deeply'),
    );
    expect(
      (await call('2 + 2', precision: 99))['error'],
      contains('precision'),
    );
    expect(
      (await call('1' * 501))['error'],
      contains('too long'),
    );
  });

  test('tool metadata documents supported operations and caps', () {
    expect(tool.name, 'calculator');
    expect(
      tool.description,
      allOf(
        contains('abs('),
        contains('min('),
        contains('max('),
        contains('round('),
      ),
    );
    final properties = tool.parameters['properties'] as Map;
    expect(
      (properties['precision'] as Map)['description'],
      contains('0-${AppConfig.calculatorMaxPrecision}'),
    );
  });

  test('system prompt includes calculator guidance only when present',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add(jsonDecode(body) as Map<String, Object?>);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'OK.'},
          },
        ],
      }));
      await request.response.close();
    });

    final messages = [
      ChatMessage(
        id: 'u1',
        role: MessageRole.user,
        text: 'What is 2 + 2?',
        createdAt: DateTime.utc(2026, 12, 15),
      ),
    ];
    Future<String> promptFor(List<AssistantTool> tools) async {
      final engine = OpenCodeGoReplyEngine(
        baseUrl: 'http://${server.address.host}:${server.port}',
        tools: tools,
      );
      final reply = await engine.replyTo(messages, apiKey: 'test');
      expect(reply.text, 'OK.');
      final requestMessages = (requests.last['messages'] as List)
          .cast<Map<String, Object?>>();
      return requestMessages
          .firstWhere((message) => message['role'] == 'system')['content']
          as String;
    }

    final withCalculator = await promptFor([const CalculatorTool()]);
    expect(withCalculator, contains('server-side tools: calculator'));
    expect(withCalculator, contains('Use the calculator tool only for arithmetic'));
    expect(withCalculator, contains('use it directly without another call'));

    final withoutCalculator = await promptFor([_StubTool()]);
    expect(withoutCalculator, isNot(contains('Use the calculator tool')));

    await server.close(force: true);
  });
}
