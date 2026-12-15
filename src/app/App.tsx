import { ChatScreen } from '../features/chat/components/ChatScreen'
import { useChat } from '../features/chat/useChat'

export function App() {
  const chat = useChat()

  return (
    <ChatScreen
      isLoading={chat.isLoading}
      loadError={chat.loadError}
      onRetry={chat.refresh}
      messages={chat.messages}
      totalMessages={chat.totalMessages}
      contract={chat.contract}
      isSending={chat.isSending}
      sendError={chat.sendError}
      onSend={chat.send}
      onNew={chat.newChat}
    />
  )
}
