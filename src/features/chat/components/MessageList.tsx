import { useEffect, useRef } from 'react'
import { Sparkles } from 'lucide-react'
import { formatMessageTime, messageAuthorLabel } from '../format'
import type { ChatMessage } from '../types'

export interface MessageListProps {
  messages: ChatMessage[]
  isSending: boolean
}

export function MessageList({ messages, isSending }: MessageListProps) {
  const scrollRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    const element = scrollRef.current
    if (!element) return
    const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    element.scrollTo({ top: element.scrollHeight, behavior: reduce ? 'auto' : 'smooth' })
  }, [messages.length, isSending])

  return (
    <div
      ref={scrollRef}
      role="log"
      aria-live="polite"
      aria-relevant="additions"
      aria-label="Conversation"
      className="chat-scroll h-full overflow-y-auto px-4 pb-44 pt-24 sm:px-6 sm:pb-48 sm:pt-28"
    >
      <ol className="mx-auto flex w-full max-w-6xl flex-col gap-5 sm:gap-6">
        {messages.map((message) =>
          message.role === 'user' ? (
            <UserMessage key={message.id} message={message} />
          ) : (
            <BotMessage key={message.id} message={message} />
          ),
        )}
        {isSending && messages.at(-1)?.role === 'user' && <WaitingReply />}
      </ol>
    </div>
  )
}

function UserMessage({ message }: { message: ChatMessage }) {
  return (
    <li className="message-enter flex flex-col items-end">
      <div className="max-w-[86%] rounded-[22px] rounded-br-[6px] bg-primary px-4 py-2.5 text-on-primary shadow-elevation-1 sm:max-w-[68%] sm:px-5 sm:py-3">
        <p className="whitespace-pre-wrap break-words text-[0.93rem] leading-relaxed">
          {message.text}
        </p>
      </div>
      <span className="mt-1.5 pr-2 text-[0.68rem] font-medium text-muted">
        {formatMessageTime(message.createdAt)}
      </span>
    </li>
  )
}

/** Bot replies are intentionally bubble-free: plain text on the Material surface. */
function BotMessage({ message }: { message: ChatMessage }) {
  return (
    <li className="message-enter flex items-start gap-3">
      <span
        aria-hidden="true"
        className="mt-0.5 grid h-9 w-9 shrink-0 place-items-center rounded-full bg-surface-3 text-ink"
      >
        <Sparkles size={16} strokeWidth={2} />
      </span>
      <div className="min-w-0 pt-0.5">
        <div className="flex items-baseline gap-2">
          <p className="text-xs font-semibold text-ink">{messageAuthorLabel('bot')}</p>
          <span className="text-[0.68rem] font-medium text-muted">
            {formatMessageTime(message.createdAt)}
          </span>
        </div>
        <p className="mt-1 whitespace-pre-wrap break-words text-[0.97rem] leading-relaxed text-ink">
          {message.text}
        </p>
      </div>
    </li>
  )
}

function WaitingReply() {
  return (
    <li className="message-enter flex items-start gap-3" aria-label="Waiting for Sky">
      <span
        aria-hidden="true"
        className="mt-0.5 grid h-9 w-9 shrink-0 place-items-center rounded-full bg-surface-3 text-ink"
      >
        <Sparkles size={16} strokeWidth={2} />
      </span>
      <div className="pt-0.5">
        <p className="text-xs font-semibold text-ink">{messageAuthorLabel('bot')}</p>
        <span className="mt-2 flex h-5 items-center gap-1.5" aria-hidden="true">
          {[0, 1, 2].map((dot) => (
            <span
              key={dot}
              className="wait-dot h-1.5 w-1.5 rounded-full bg-muted"
              style={{ animationDelay: `${dot * 160}ms` }}
            />
          ))}
        </span>
      </div>
    </li>
  )
}
