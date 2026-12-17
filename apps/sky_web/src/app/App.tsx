import { useState } from 'react'
import { ChatScreen } from '../features/chat/components/ChatScreen'
import { useChat } from '../features/chat/useChat'
import { SettingsScreen } from '../features/settings/components/SettingsScreen'
import { useSettings } from '../features/settings/useSettings'
import { useModel } from '../features/settings/useModel'
import { useTheme } from '../features/settings/useTheme'

type Screen = 'chat' | 'settings'

export function App() {
  const settings = useSettings()
  const chat = useChat({ apiKey: settings.apiKey })
  const theme = useTheme()
  const modelState = useModel()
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
          busyActionId={chat.busyActionId}
          onConfirmAction={chat.confirmAction}
          onCancelAction={chat.cancelAction}
          onSend={chat.send}
          onNew={chat.newChat}
          onOpenSettings={() => setScreen('settings')}
        />
      </div>
      {showSettings && (
        <SettingsScreen
          theme={theme.preference}
          onThemeChange={theme.setPreference}
          themeLoading={theme.isLoading}
          themeError={theme.loadError}
          onRetryTheme={theme.retry}
          apiKey={settings.apiKey}
          onApiKeyChange={settings.setApiKey}
          model={modelState.model}
          onModelChange={modelState.setModel}
          modelError={modelState.error}
          onBack={() => setScreen('chat')}
        />
      )}
    </>
  )
}
