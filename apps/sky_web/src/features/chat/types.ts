import type { SentExchange } from '../../shared/contract.gen'

// Wire types are generated from the core: edit packages/sky_core/lib/src/application/contract.dart.
export type {
  ActionResponse,
  ApiError,
  AppSettings,
  ChatAction,
  ChatContract,
  ChatExchange,
  ChatList,
  ChatMessage,
  Contract,
  MessageRole,
  ModelCatalog,
  ModelInfo,
  PendingActionStatus,
  SentExchange,
  SettingsLimits,
  ThemePreference,
} from '../../shared/contract.gen'

/** UI-only stream/controller shapes. */
export interface SendError {
  message: string
  field?: string
}

export interface StreamStatus {
  phase: 'thinking' | 'tools'
  round: number
}

export interface StreamHandlers {
  onStatus?: (status: StreamStatus) => void
  onDelta?: (text: string) => void
  onReset?: () => void
  onDone?: (sent: SentExchange) => void
  onError?: (error: { message: string; field?: string }) => void
}
