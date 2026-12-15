enum ToolEffect { read, write, destructive }

abstract interface class AssistantTool {
  String get name;
  String get description;
  Map<String, Object?> get parameters;
  Future<String> call(Map<String, Object?> arguments);
}

abstract interface class OperationTool implements AssistantTool {
  /// Classifies a call from its arguments. Unknown/invalid ops return read
  /// (they will fail validation without side effects).
  ToolEffect effectOf(Map<String, Object?> arguments);
}
