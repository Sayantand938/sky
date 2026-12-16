import 'dart:convert';
import 'dart:io';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// Fails when [json] does not have exactly the keys and types [type] declares.
void expectShape(String type, Object? json) {
  final fields = wireTypes[type];
  expect(fields, isNotNull, reason: 'no wire type $type');
  expect(json, isA<Map<String, Object?>>(), reason: type);
  final map = json as Map<String, Object?>;
  final required = {
    for (final e in fields!.entries)
      if (!e.value.endsWith('?')) e.key,
  };
  expect(map.keys.toSet().difference(fields.keys.toSet()), isEmpty,
      reason: '$type has undeclared keys');
  expect(required.difference(map.keys.toSet()), isEmpty,
      reason: '$type is missing keys');
  final enums = wireEnums();
  for (final MapEntry(:key, :value) in map.entries) {
    final raw = fields[key]!;
    final optional = raw.endsWith('?');
    final t = optional ? raw.substring(0, raw.length - 1) : raw;
    if (optional && value == null) continue;
    if (t.endsWith('[]')) {
      expect(value, isA<List<Object?>>(), reason: '$type.$key');
      for (final v in value as List) {
        _expectValue(t.substring(0, t.length - 2), v, '$type.$key', enums);
      }
    } else {
      _expectValue(t, value, '$type.$key', enums);
    }
  }
}

void _expectValue(
  String t,
  Object? v,
  String where,
  Map<String, List<String>> enums,
) {
  if (enums.containsKey(t)) {
    expect(v, isA<String>(), reason: where);
    expect(enums[t], contains(v), reason: '$where enum value');
    return;
  }
  switch (t) {
    case 'string':
      expect(v, isA<String>(), reason: where);
    case 'number':
      expect(v, isA<num>(), reason: where);
    case 'boolean':
      expect(v, isA<bool>(), reason: where);
    default:
      expectShape(t, v);
  }
}

void main() {
  final at = DateTime.utc(2026, 12, 15, 10);
  final action = PendingAction(
    id: 'action_1',
    replyMessageId: 'm1-reply',
    tool: 'finance',
    arguments: const {'op': 'delete'},
    summary: 'Delete it?',
    status: PendingActionStatus.pending,
    createdAt: at,
    expiresAt: at.add(const Duration(minutes: 15)),
  );
  final message = ChatMessage(
    id: 'm1-reply',
    role: MessageRole.bot,
    text: 'Done',
    createdAt: at,
    actions: [action],
  );
  final sent = SentExchange(
    exchange: ChatExchange(
      userMessage: ChatMessage(
        id: 'm1',
        role: MessageRole.user,
        text: 'hello',
        createdAt: at,
      ),
      replyMessage: message,
    ),
    totalMessages: 2,
  );

  test('every emitted JSON matches its declared wire type', () {
    expectShape('ChatAction', action.toJson());
    expectShape('ChatMessage', message.toJson());
    expectShape(
      'ChatMessage',
      ChatMessage(
        id: 'plain',
        role: MessageRole.user,
        text: 'hi',
        createdAt: at,
      ).toJson(),
    );
    expectShape(
      'ChatList',
      const ChatPage(
        messages: [],
        totalMessages: 0,
      ).toJson(),
    );
    expectShape(
      'ChatList',
      ChatPage(messages: [message], totalMessages: 1).toJson(),
    );
    expectShape('ChatContract', ChatContract.current.toJson());
    expectShape('SentExchange', sent.toJson());
    expectShape(
      'ActionResponse',
      ActionResponse(
        action: action,
        message: message,
        totalMessages: 3,
      ).toJson(),
    );
    expectShape(
      'ActionResponse',
      ActionResponse(action: action, message: null, totalMessages: 0).toJson(),
    );
    expectShape('ApiError', const ApiFailure(400, 'x', 'theme').toJson());
    expectShape('ApiError', const ApiFailure(404, 'x').toJson());
    expectShape(
      'ModelCatalog',
      const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [ModelInfo(id: 'm', name: 'M')],
      ).toJson(),
    );
    expectShape('AppSettings', AppSettings.defaults.toJson());
    expectShape('SettingsLimits', SettingsLimits.toJson());
    expectShape('Contract', contractLimits());
  });

  test('contract/contract.json is up to date', () {
    final file = File('../../contract/contract.json');
    expect(file.existsSync(), isTrue, reason: 'run `just gen`');
    expect(jsonDecode(file.readAsStringSync()), contractJson(),
        reason: 'run `just gen`');
  });
}
