export type MessageRole = 'user' | 'bot'

export interface ChatMessage {
  id: string
  role: MessageRole
  text: string
  createdAt: string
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

export interface SendError {
  message: string
  field?: string
}
