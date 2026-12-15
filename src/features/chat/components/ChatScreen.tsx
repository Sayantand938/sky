import { MessageCircle, RotateCw, WifiOff } from 'lucide-react'
import { APP_NAME } from '../../../config/app'
import { Button } from '../../../shared/ui/Button'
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
  onSend: (text: string) => Promise<boolean>
  onNew: () => Promise<boolean>
}

export function ChatScreen(props: ChatScreenProps) {
  const offline = props.loadError !== null
  const connection = props.isLoading ? 'Connecting…' : offline ? 'Offline' : 'Online'
  const dot = props.isLoading ? 'bg-muted' : offline ? 'bg-ink' : 'bg-ok'

  return (
    <main className="material-surface relative isolate h-dvh w-full overflow-hidden text-ink">
      <header className="absolute inset-x-0 top-0 z-20 bg-[#0d0d0d]/85 backdrop-blur-xl">
        <div className="mx-auto flex h-16 w-full max-w-7xl items-center justify-between gap-3 px-4 sm:px-6">
          <div className="flex min-w-0 items-center gap-3">
            <div
              aria-hidden="true"
              className="grid h-10 w-10 shrink-0 place-items-center rounded-full bg-primary text-on-primary shadow-elevation-1"
            >
              <MessageCircle size={19} strokeWidth={2.2} />
            </div>
            <div className="min-w-0">
              <h1 className="truncate text-[1.08rem] font-semibold leading-none tracking-[-0.01em]">
                {APP_NAME}
              </h1>
              <p className="mt-1.5 flex items-center gap-1.5 text-xs font-medium text-muted">
                <span aria-hidden="true" className={`h-1.5 w-1.5 rounded-full ${dot}`} />
                {connection}
              </p>
            </div>
          </div>
          <span className="shrink-0 rounded-full bg-surface-2 px-3 py-1.5 text-xs font-medium text-muted">
            {props.isLoading ? 'Loading' : offline ? 'Offline' : messageCountLabel(props.totalMessages)}
          </span>
        </div>
      </header>

      <ChatBody {...props} />

      <div
        aria-hidden="true"
        className="composer-scrim pointer-events-none absolute inset-x-0 bottom-0 z-10 h-28 sm:h-32"
      />

      <Composer
        maxLength={props.contract?.textMaxLength ?? null}
        isSending={props.isSending}
        disabled={props.isLoading || offline}
        error={props.sendError}
        onSend={props.onSend}
        onNew={props.onNew}
      />
    </main>
  )
}

function ChatBody(props: ChatScreenProps) {
  if (props.loadError !== null) {
    return (
      <div
        role="alert"
        className="flex h-full flex-col items-center justify-center px-6 pb-40 pt-24 text-center sm:pb-44 sm:pt-28"
      >
        <div className="grid h-16 w-16 place-items-center rounded-full bg-surface-2 text-ink shadow-elevation-1">
          <WifiOff size={25} strokeWidth={1.8} />
        </div>
        <h2 className="mt-5 text-2xl font-semibold tracking-[-0.02em]">Sky is offline.</h2>
        <p className="mt-2 max-w-md text-sm leading-relaxed text-muted">{props.loadError}</p>
        <Button variant="primary" className="mt-6" onClick={props.onRetry}>
          <RotateCw size={15} strokeWidth={2.2} />
          Retry
        </Button>
      </div>
    )
  }

  if (props.isLoading) {
    return (
      <div
        aria-busy="true"
        aria-label="Loading conversation"
        className="h-full overflow-hidden px-4 pb-44 pt-24 sm:px-6 sm:pb-48 sm:pt-28"
      >
        <div className="mx-auto w-full max-w-6xl space-y-6">
          <div className="flex justify-end">
            <div className="h-12 w-1/3 animate-pulse rounded-[22px] rounded-br-[6px] bg-white/[0.08] sm:w-1/4" />
          </div>
          <div className="flex items-start gap-3">
            <div className="mt-0.5 h-9 w-9 shrink-0 animate-pulse rounded-full bg-white/[0.08]" />
            <div className="space-y-2.5 pt-0.5">
              <div className="h-3 w-16 animate-pulse rounded-full bg-white/[0.07]" />
              <div className="h-4 w-44 animate-pulse rounded-full bg-white/[0.06]" />
            </div>
          </div>
          <div className="flex justify-end">
            <div className="h-12 w-2/5 animate-pulse rounded-[22px] rounded-br-[6px] bg-white/[0.08] sm:w-1/3" />
          </div>
          <div className="flex items-start gap-3">
            <div className="mt-0.5 h-9 w-9 shrink-0 animate-pulse rounded-full bg-white/[0.08]" />
            <div className="space-y-2.5 pt-0.5">
              <div className="h-3 w-16 animate-pulse rounded-full bg-white/[0.07]" />
              <div className="h-4 w-56 animate-pulse rounded-full bg-white/[0.06]" />
            </div>
          </div>
        </div>
      </div>
    )
  }

  if (props.messages.length === 0) {
    return (
      <div className="flex h-full flex-col items-center justify-center px-6 pb-40 pt-24 text-center sm:pb-44 sm:pt-28">
        <div className="grid h-16 w-16 place-items-center rounded-full bg-surface-2 text-ink shadow-elevation-1">
          <MessageCircle size={26} strokeWidth={1.9} />
        </div>
        <h2 className="mt-5 text-2xl font-semibold tracking-[-0.02em] sm:text-3xl">
          No messages yet.
        </h2>
        <p className="mt-2 max-w-sm text-sm leading-relaxed text-muted">
          Send a message to Sky. Try ping to test the link.
        </p>
        <button
          type="button"
          disabled={props.isSending}
          onClick={() => void props.onSend('ping')}
          className="pressable mt-6 inline-flex items-center gap-2 rounded-full bg-primary px-5 py-2.5 text-sm font-medium text-on-primary shadow-elevation-1 hover:bg-white disabled:cursor-not-allowed disabled:opacity-50"
        >
          {props.isSending ? 'Sending…' : 'Send ping'}
        </button>
      </div>
    )
  }

  return <MessageList messages={props.messages} isSending={props.isSending} />
}
