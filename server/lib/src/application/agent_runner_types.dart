part of 'agent_runner.dart';

class _PreparedCall {
  const _PreparedCall({
    required this.call,
    required this.tool,
    required this.arguments,
    required this.parseError,
    required this.effect,
  });

  final _ToolCall call;
  final AssistantTool? tool;
  final Map<String, Object?>? arguments;
  final String? parseError;
  final ToolEffect effect;
}

class _ParsedArguments {
  const _ParsedArguments(this.arguments) : error = null;
  const _ParsedArguments.empty()
      : arguments = const <String, Object?>{},
        error = null;
  const _ParsedArguments.error(this.error) : arguments = null;

  final Map<String, Object?>? arguments;
  final String? error;
}

