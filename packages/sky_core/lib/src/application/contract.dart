import '../domain/chat_contract.dart';
import '../domain/chat_message.dart';
import '../domain/pending_action.dart';
import '../domain/settings.dart';

/// The wire contract: every JSON shape the web app reads, keyed by its
/// TypeScript name. `tool/export_contract.dart` writes it to
/// `contract/contract.json`; `apps/sky_web/scripts/gen-contract.mjs` turns that
/// into `src/shared/contract.gen.ts`. Add a type here when a response gains one.
///
/// Field types: `string`, `number`, `boolean`, another type's name, an enum
/// name, `<T>[]`. A trailing `?` marks a key that may be absent.
const wireTypes = <String, Map<String, String>>{
  'ChatAction': {
    'id': 'string',
    'summary': 'string',
    'status': 'PendingActionStatus',
    'expiresAt': 'string',
  },
  'ChatMessage': {
    'id': 'string',
    'role': 'MessageRole',
    'text': 'string',
    'createdAt': 'string',
    'actions': 'ChatAction[]?',
  },
  'ChatList': {'messages': 'ChatMessage[]', 'totalMessages': 'number'},
  'ChatContract': {
    'idMaxLength': 'number',
    'textMaxLength': 'number',
    'defaultModel': 'string',
    'defaultModelName': 'string',
  },
  'ChatExchange': {
    'userMessage': 'ChatMessage',
    'replyMessage': 'ChatMessage',
  },
  'SentExchange': {
    'userMessage': 'ChatMessage',
    'replyMessage': 'ChatMessage',
    'totalMessages': 'number',
  },
  'ActionResponse': {
    'action': 'ChatAction',
    'message': 'ChatMessage?',
    'totalMessages': 'number',
  },
  'ApiError': {'error': 'string', 'field': 'string?'},
  'ModelInfo': {'id': 'string', 'name': 'string'},
  'ModelCatalog': {'defaultModel': 'string', 'models': 'ModelInfo[]'},
  'AppSettings': {'theme': 'ThemePreference', 'model': 'ChatModel'},
  'SettingsLimits': {
    'themeDefault': 'ThemePreference',
    'themeValues': 'ThemePreference[]',
    'modelDefault': 'ChatModel',
    'modelValues': 'ChatModel[]',
  },
  'Contract': {'chat': 'ChatContract', 'settings': 'SettingsLimits'},
};

/// Enum ids the client may send or display.
Map<String, List<String>> wireEnums() => {
      'MessageRole': [for (final role in MessageRole.values) role.name],
      'PendingActionStatus': [
        for (final status in PendingActionStatus.values) status.name,
      ],
      'ThemePreference': [
        for (final theme in ThemePreference.values) theme.name,
      ],
      'ChatModel': [for (final model in ChatModel.values) model.name],
    };

/// Body of `GET /api/contract`. Values stay runtime data: the web app reads
/// them from the API, never from generated code.
Map<String, Object?> contractLimits() => {
      'chat': ChatContract.current.toJson(),
      'settings': SettingsLimits.toJson(),
    };

Map<String, Object?> contractJson() => {
      'types': wireTypes,
      'enums': wireEnums(),
    };
