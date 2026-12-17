import { useEffect, useRef } from 'react'
import { Sparkles } from 'lucide-react'
import ReactMarkdown from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { Button } from '../../../shared/ui/Button'
import { formatMessageTime, messageAuthorLabel } from '../format'
import type { ChatAction, ChatMessage } from '../types'

export interface MessageListProps {
  messages: ChatMessage[]
  isSending: boolean
  busyActionId?: string | null
  onConfirmAction?: (id: string) => Promise<boolean>
  onCancelAction?: (id: string) => Promise<boolean>
}

export function MessageList({
  messages,
  isSending,
  busyActionId = null,
  onConfirmAction,
  onCancelAction,
}: MessageListProps) {
  const scrollRef = useRef<HTMLDivElement>(null)
  const lastText = messages.at(-1)?.text ?? ''

  useEffect(() => {
    const element = scrollRef.current
    if (!element) return
    const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    element.scrollTo({ top: element.scrollHeight, behavior: reduce ? 'auto' : 'smooth' })
  }, [messages.length, lastText, isSending])

  return (
    <div
      data-k="message-list"
      ref={scrollRef}
      role="log"
      aria-live="polite"
      aria-relevant="additions"
      aria-label="Conversation"
      className="scroll-thin h-full overflow-y-auto px-4 pb-10 pt-6 sm:px-6 sm:pb-12 sm:pt-8"
    >
      <ol className="mx-auto flex w-full max-w-3xl flex-col gap-6">
        {messages.map((message) =>
          message.role === 'user' ? (
            <UserMessage key={message.id} message={message} />
          ) : (
            <BotMessage
              key={message.id}
              message={message}
              isSending={isSending}
              busyActionId={busyActionId}
              onConfirmAction={onConfirmAction}
              onCancelAction={onCancelAction}
            />
          ),
        )}
      </ol>
    </div>
  )
}

function UserMessage({ message }: { message: ChatMessage }) {
  return (
    <li data-k={`user-message-${message.id}`} className="message-enter flex flex-col items-end">
      <div data-k={`user-bubble-${message.id}`} className="max-w-[88%] rounded-[20px] rounded-br-[6px] bg-primary px-4 py-2.5 text-on-primary shadow-elevation-1 sm:max-w-[72%] sm:px-5 sm:py-3">
        <p className="whitespace-pre-wrap break-words text-[0.9rem] leading-[1.65] [overflow-wrap:anywhere]">
          {message.text}
        </p>
      </div>
      <span data-k={`user-time-${message.id}`} className="mt-1.5 pr-1 text-xs font-medium tabular-nums text-muted">
        {formatMessageTime(message.createdAt)}
      </span>
    </li>
  )
}

const STATUS_LABELS: Record<Exclude<ChatAction['status'], 'pending'>, string> = {
  confirmed: 'Confirmed',
  cancelled: 'Cancelled',
  expired: 'Expired',
  failed: 'Failed',
}

function BotMessage({
  message,
  isSending,
  busyActionId,
  onConfirmAction,
  onCancelAction,
}: {
  message: ChatMessage
  isSending: boolean
  busyActionId: string | null
  onConfirmAction?: (id: string) => Promise<boolean>
  onCancelAction?: (id: string) => Promise<boolean>
}) {
  const waiting = message.text === '' && isSending
  const actions = message.actions ?? []
  return (
    <li data-k={`bot-message-${message.id}`} className="message-enter flex items-start gap-3">
      <span
        data-k={`bot-avatar-${message.id}`}
        aria-hidden="true"
        className="mt-0.5 grid h-8 w-8 shrink-0 place-items-center rounded-full bg-surface-3 text-ink"
      >
        <Sparkles size={14} strokeWidth={2} />
      </span>
      <div className="min-w-0 flex-1 pt-0.5">
        <div className="flex flex-wrap items-baseline gap-x-2 gap-y-0.5">
          <p data-k={`bot-author-${message.id}`} className="text-xs font-semibold text-ink">{messageAuthorLabel('bot')}</p>
          <span data-k={`bot-time-${message.id}`} className="text-xs font-normal tabular-nums text-muted">
            {formatMessageTime(message.createdAt)}
          </span>
        </div>
        {waiting ? (
          <span data-k={`bot-waiting-${message.id}`} className="mt-2 flex h-5 items-center gap-1.5" aria-label="Waiting for Sky">
            {[0, 1, 2].map((dot) => (
              <span
                key={dot}
                className="wait-dot h-1.5 w-1.5 rounded-full bg-muted"
                style={{ animationDelay: `${dot * 160}ms` }}
              />
            ))}
          </span>
        ) : (
          <div data-k={`bot-body-${message.id}`} className="markdown mt-1.5 max-w-[68ch] break-words text-[0.93rem] leading-[1.7] text-ink [overflow-wrap:anywhere]">
            <ReactMarkdown
              remarkPlugins={[remarkGfm]}
              components={{
                a: ({ children, ...props }) => (
                  <a {...props} target="_blank" rel="noopener noreferrer">
                    {children}
                  </a>
                ),
              }}
            >
              {message.text}
            </ReactMarkdown>
          </div>
        )}
        {actions.length > 0 && (
          <div className="mt-2 flex flex-col gap-2">
            {actions.map((action) =>
              action.status === 'pending' ? (
                <div key={action.id} className="flex flex-wrap items-center gap-2">
                  <Button
                    data-k={`action-confirm-${action.id}`}
                    variant="primary"
                    size="sm"
                    disabled={busyActionId !== null}
                    onClick={() => void onConfirmAction?.(action.id)}
                  >
                    {busyActionId === action.id ? 'Working…' : 'Confirm'}
                  </Button>
                  <Button
                    data-k={`action-cancel-${action.id}`}
                    variant="ghost"
                    size="sm"
                    disabled={busyActionId !== null}
                    onClick={() => void onCancelAction?.(action.id)}
                  >
                    Cancel
                  </Button>
                </div>
              ) : (
                <span key={action.id} data-k={`action-status-${action.id}`} className="text-xs font-medium text-muted">
                  {STATUS_LABELS[action.status]}
                </span>
              ),
            )}
          </div>
        )}
      </div>
    </li>
  )
}
