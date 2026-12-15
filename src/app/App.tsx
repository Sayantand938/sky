import { useState } from 'react'
import { ChatScreen } from '../features/chat/components/ChatScreen'
import { useChat } from '../features/chat/useChat'
import { SettingsScreen } from '../features/settings/components/SettingsScreen'
import { useTheme } from '../features/settings/useTheme'

type Screen = 'chat' | 'settings'

export function App() {
  const chat = useChat()
  const theme = useTheme()
  const [screen, setScreen] = useState<Screen>('chat')
  const showSettings = screen === 'settings'

  return (
    <>
      <div hidden={showSettings} inert={showSettings}>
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
          onOpenSettings={() => setScreen('settings')}
        />
      </div>
      {showSettings && (
        <SettingsScreen
          theme={theme.preference}
          onThemeChange={theme.setPreference}
          onBack={() => setScreen('chat')}
        />
      )}
    </>
  )
}
