export type MessageRole = 'user' | 'bot'

export type PendingActionStatus = 'pending' | 'confirmed' | 'cancelled' | 'expired' | 'failed'

export interface ChatAction {
  id: string
  summary: string
  status: PendingActionStatus
  expiresAt: string
}

export interface ChatMessage {
  id: string
  role: MessageRole
  text: string
  createdAt: string
  actions?: ChatAction[]
}

export interface ChatList {
  messages: ChatMessage[]
  totalMessages: number
}

export interface ChatContract {
  idMaxLength: number
  textMaxLength: number
  defaultModel: string
  defaultModelName: string
}

export interface ChatExchange {
  userMessage: ChatMessage
  replyMessage: ChatMessage
}

export interface SentExchange extends ChatExchange {
  totalMessages: number
}

export interface ActionResponse {
  action: ChatAction
  message: ChatMessage
  totalMessages: number
}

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
