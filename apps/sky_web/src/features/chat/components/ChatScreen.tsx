import { RotateCw, Settings as SettingsIcon, WifiOff } from 'lucide-react'
import { APP_NAME } from '../../../config/app'
import { Button } from '../../../shared/ui/Button'
import { Skeleton } from '../../../shared/ui/Skeleton'
import { SkyLogo } from '../../../shared/ui/SkyLogo'
import { Tag } from '../../../shared/ui/Tag'
import { messageCountLabel } from '../format'
import type { ChatContract, ChatMessage, SendError } from '../types'
import { Composer } from './Composer'
import { MessageList } from './MessageList'

export interface ChatScreenProps {
  isLoading: boolean
  loadError: string | null
  onRetry: () => void
  messages: ChatMessage[]
  totalMessages: number
  contract: ChatContract | null
  isSending: boolean
  sendError: SendError | null
  busyActionId: string | null
  onConfirmAction: (id: string) => Promise<boolean>
  onCancelAction: (id: string) => Promise<boolean>
  onSend: (text: string) => Promise<boolean>
  onNew: () => Promise<boolean>
  onOpenSettings: () => void
}

export function ChatScreen(props: ChatScreenProps) {
  const offline = props.loadError !== null
  const connection = props.isLoading ? 'Connecting…' : offline ? 'Offline' : 'Online'
  const dot = props.isLoading
    ? 'bg-muted'
    : offline
      ? 'border border-ink bg-transparent'
      : 'bg-ok'

  return (
    <main data-k="chat-surface" className="material-surface flex h-dvh w-full flex-col overflow-hidden text-ink">
      <header data-k="header" className="z-20 shrink-0 border-b border-line/70 bg-canvas/80 px-4 pt-[env(safe-area-inset-top)] backdrop-blur-xl sm:px-6">
        <div className="mx-auto flex h-16 w-full max-w-3xl items-center justify-between gap-3">
          <div className="flex min-w-0 items-center gap-3">
            <div
              data-k="header-brand"
              aria-hidden="true"
              className="bg-primary text-on-primary grid h-9 w-9 shrink-0 place-items-center rounded-full shadow-elevation-1 [[data-theme=light]_&]:border [[data-theme=light]_&]:border-line-strong [[data-theme=light]_&]:bg-surface-3 [[data-theme=light]_&]:text-ink"
            >
              <SkyLogo className="h-5 w-5" />
            </div>
            <div className="min-w-0">
              <h1 data-k="header-title" className="truncate text-base font-semibold leading-none tracking-[-0.01em]">
                {APP_NAME}
              </h1>
              <p data-k="header-status" className="mt-1.5 flex items-center gap-1.5 text-xs font-medium leading-none text-muted">
                <span aria-hidden="true" className={`h-1.5 w-1.5 rounded-full ${dot}`} />
                {connection}
              </p>
            </div>
          </div>
          <div className="flex shrink-0 items-center gap-1">
            <Tag data-k="header-count">
              {props.isLoading ? 'Loading' : offline ? 'Offline' : messageCountLabel(props.totalMessages)}
            </Tag>
            <Button
              data-k="header-settings"
              variant="ghost"
              size="iconSm"
              aria-label="Open settings"
              onClick={props.onOpenSettings}
            >
              <SettingsIcon size={18} strokeWidth={1.9} aria-hidden="true" />
            </Button>
          </div>
        </div>
      </header>

      <div className="relative min-h-0 flex-1">
        <ChatBody {...props} />
      </div>

      <footer data-k="footer" className="z-20 shrink-0 px-4 pb-[max(0.75rem,env(safe-area-inset-bottom))] pt-2 sm:px-6 sm:pb-5 sm:pt-3">
        <Composer
          maxLength={props.contract?.textMaxLength ?? null}
          isSending={props.isSending}
          disabled={props.isLoading || offline}
          error={props.sendError}
          onSend={props.onSend}
          onNew={props.onNew}
        />
      </footer>
    </main>
  )
}

function ChatBody(props: ChatScreenProps) {
  if (props.loadError !== null) {
    return (
      <div
        data-k="chat-offline"
        role="alert"
        className="scroll-thin flex h-full flex-col items-center justify-center overflow-y-auto px-6 py-10 text-center"
      >
        <div data-k="chat-offline-icon" className="grid h-14 w-14 place-items-center rounded-full border border-line bg-surface-2 text-ink">
          <WifiOff size={22} strokeWidth={1.8} aria-hidden="true" />
        </div>
        <h2 data-k="chat-offline-title" className="mt-5 text-balance text-2xl font-semibold tracking-[-0.02em]">
          Sky is offline.
        </h2>
        <p data-k="chat-offline-body" className="mt-2 max-w-sm text-sm leading-relaxed text-muted">{props.loadError}</p>
        <Button data-k="chat-offline-retry" variant="primary" className="mt-6" onClick={props.onRetry}>
          <RotateCw size={14} strokeWidth={2.2} aria-hidden="true" />
          Retry
        </Button>
      </div>
    )
  }

  if (props.isLoading) {
    return (
      <div
        data-k="chat-loading"
        role="status"
        aria-busy="true"
        aria-label="Loading conversation"
        className="h-full overflow-hidden px-4 py-6 sm:px-6 sm:py-8"
      >
        <div className="mx-auto w-full max-w-3xl space-y-6" aria-hidden="true">
          <div className="flex justify-end">
            <Skeleton className="h-12 w-1/3 rounded-[20px] rounded-br-[6px] bg-ink/[0.08] sm:w-1/4" />
          </div>
          <div className="flex items-start gap-3">
            <Skeleton className="mt-0.5 h-8 w-8 shrink-0 rounded-full bg-ink/[0.08]" />
            <div className="space-y-2.5 pt-0.5">
              <Skeleton className="h-3 w-16 rounded-full bg-ink/[0.07]" />
              <Skeleton className="h-4 w-44 rounded-full bg-ink/[0.06]" />
            </div>
          </div>
          <div className="flex justify-end">
            <Skeleton className="h-12 w-2/5 rounded-[20px] rounded-br-[6px] bg-ink/[0.08] sm:w-1/3" />
          </div>
          <div className="flex items-start gap-3">
            <Skeleton className="mt-0.5 h-8 w-8 shrink-0 rounded-full bg-ink/[0.08]" />
            <div className="space-y-2.5 pt-0.5">
              <Skeleton className="h-3 w-16 rounded-full bg-ink/[0.07]" />
              <Skeleton className="h-4 w-56 rounded-full bg-ink/[0.06]" />
            </div>
          </div>
        </div>
      </div>
    )
  }

  if (props.messages.length === 0) {
    return (
      <div data-k="chat-empty" className="scroll-thin flex h-full flex-col items-center justify-center overflow-y-auto px-6 py-10 text-center">
        <div
          data-k="chat-empty-logo"
          aria-hidden="true"
          className="bg-primary text-on-primary grid h-14 w-14 place-items-center rounded-full shadow-elevation-2 [[data-theme=light]_&]:border [[data-theme=light]_&]:border-line-strong [[data-theme=light]_&]:bg-surface-3 [[data-theme=light]_&]:text-ink"
        >
          <SkyLogo className="h-8 w-8" />
        </div>
        <h2 data-k="chat-empty-title" className="mt-5 text-balance text-2xl font-semibold tracking-[-0.02em] sm:text-[1.75rem]">
          No messages yet.
        </h2>
        <p data-k="chat-empty-body" className="mt-2 max-w-sm text-sm leading-relaxed text-muted">
          Ask Sky anything to get started.
        </p>
        <Button
          data-k="chat-empty-say-hello"
          variant="primary"
          className="mt-6"
          disabled={props.isSending}
          onClick={() => void props.onSend('hello')}
        >
          {props.isSending ? 'Sending…' : 'Say hello'}
        </Button>
      </div>
    )
  }

  return (
    <MessageList
      messages={props.messages}
      isSending={props.isSending}
      busyActionId={props.busyActionId}
      onConfirmAction={props.onConfirmAction}
      onCancelAction={props.onCancelAction}
    />
  )
}
