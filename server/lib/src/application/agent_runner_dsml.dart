part of 'agent_runner.dart';

const String _dsmlMarker = '｜DSML｜';
const String _dsmlHoldback = '<｜DSML｜';

final RegExp _dsmlInvokePattern = RegExp(
  r'<｜DSML｜\s*invoke\b([^>]*)>(.*?)</｜DSML｜\s*invoke>',
  dotAll: true,
);
final RegExp _dsmlParameterPattern = RegExp(
  r'<｜DSML｜\s*parameter\b([^>]*)>(.*?)</｜DSML｜\s*parameter>',
  dotAll: true,
);
final RegExp _dsmlNameAttribute =
    RegExp(r'''name\s*=\s*["']([^"']+)["']''');
final RegExp _dsmlStringAttribute =
    RegExp(r'''string\s*=\s*["'](true|false)["']''', caseSensitive: false);
final RegExp _dsmlTagPattern = RegExp(r'</?｜DSML｜[^>]*>');

_DsmlParseResult _parseDsmlToolCalls(String content, int round) {
  final calls = <_ToolCall>[];
  var index = 0;
  for (final invoke in _dsmlInvokePattern.allMatches(content)) {
    index++;
    final attributes = invoke.group(1) ?? '';
    final body = invoke.group(2) ?? '';
    final name = _dsmlNameAttribute.firstMatch(attributes)?.group(1)?.trim();
    if (name == null || name.isEmpty) continue;

    final arguments = <String, Object?>{};
    for (final parameter in _dsmlParameterPattern.allMatches(body)) {
      final parameterAttributes = parameter.group(1) ?? '';
      final rawValue = parameter.group(2) ?? '';
      final parameterName =
          _dsmlNameAttribute.firstMatch(parameterAttributes)?.group(1)?.trim();
      if (parameterName == null || parameterName.isEmpty) continue;
      final stringAttribute = _dsmlStringAttribute
          .firstMatch(parameterAttributes)
          ?.group(1)
          ?.toLowerCase();
      Object? value = rawValue;
      if (stringAttribute == 'false') {
        try {
          value = jsonDecode(rawValue.trim());
        } on FormatException {
          value = rawValue;
        }
      }
      arguments[parameterName] = value;
    }

    calls.add(_ToolCall(
      id: 'dsml_${round}_$index',
      name: name,
      arguments: jsonEncode(arguments),
    ));
  }

  final remaining = content
      .replaceAll(_dsmlInvokePattern, '')
      .replaceAll(_dsmlTagPattern, '')
      .trim();
  return _DsmlParseResult(calls: calls, remainingText: remaining);
}

class _AgentUsage {
  const _AgentUsage({
    this.promptTokens,
    this.completionTokens,
    this.cachedPromptTokens,
    this.reasoningTokens,
    this.firstTokenMs,
  });

  final int? promptTokens;
  final int? completionTokens;
  final int? cachedPromptTokens;
  final int? reasoningTokens;
  final int? firstTokenMs;
}

_AgentUsage _parseAgentUsage(Object? raw) {
  if (raw is! Map) return const _AgentUsage();
  int? intOf(String key) {
    final value = raw[key];
    return value is int ? value : null;
  }

  return _AgentUsage(
    promptTokens: intOf('prompt_tokens'),
    completionTokens: intOf('completion_tokens'),
    cachedPromptTokens: intOf('cached_prompt_tokens'),
    reasoningTokens: intOf('reasoning_tokens'),
    firstTokenMs: intOf('first_token_ms'),
  );
}

class _DsmlParseResult {
  const _DsmlParseResult({
    required this.calls,
    required this.remainingText,
  });

  final List<_ToolCall> calls;
  final String remainingText;
}

class _ToolCall {
  const _ToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final Object? arguments;

  Map<String, Object?> toJson() => {
        'id': id,
        'type': 'function',
        'function': {
          'name': name,
          'arguments': arguments is String ? arguments : jsonEncode(arguments),
        },
      };
}
