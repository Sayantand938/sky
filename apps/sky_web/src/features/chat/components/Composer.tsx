import { useEffect, useRef, useState, type FormEvent, type KeyboardEvent } from 'react'
import { CircleAlert, Send } from 'lucide-react'
import { Button } from '../../../shared/ui/Button'
import type { SendError } from '../types'

export interface ComposerProps {
  maxLength: number | null
  isSending: boolean
  disabled: boolean
  error: SendError | null
  onSend: (text: string) => Promise<boolean>
  onNew: () => Promise<boolean>
}

const NEW_CHAT_COMMAND = '/new'

export function Composer({ maxLength, isSending, disabled, error, onSend, onNew }: ComposerProps) {
  const [draft, setDraft] = useState('')
  const shouldRefocus = useRef(false)
  const textareaRef = useRef<HTMLTextAreaElement>(null)
  const unavailable = disabled || isSending
  const textInvalid = error?.field === 'text'

  useEffect(() => {
    if (textInvalid) textareaRef.current?.focus()
  }, [textInvalid, error?.message])

  useEffect(() => {
    if (unavailable || !shouldRefocus.current) return
    shouldRefocus.current = false
    textareaRef.current?.focus()
  }, [unavailable])

  async function submit(event?: FormEvent) {
    event?.preventDefault()
    if (unavailable) return
    if (draft.trim() === NEW_CHAT_COMMAND) {
      const confirmed = window.confirm(
        'Delete this chat? All messages are erased for good. Your transactions and timers are kept.',
      )
      if (!confirmed) return
      const cleared = await onNew()
      if (cleared) {
        setDraft('')
        shouldRefocus.current = true
      }
      return
    }
    const outgoing = draft
    setDraft('')
    const sent = await onSend(outgoing)
    if (!sent) setDraft(outgoing)
    shouldRefocus.current = true
  }

  function handleKeyDown(event: KeyboardEvent<HTMLTextAreaElement>) {
    if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
      event.preventDefault()
      void submit()
    }
  }

  return (
    <form onSubmit={(event) => void submit(event)} className="mx-auto w-full max-w-3xl">
      <div
        data-k="composer-shell"
        data-invalid={textInvalid ? 'true' : 'false'}
        className={`composer-shell rounded-[8px] bg-surface-2 p-2 shadow-elevation-3 ${unavailable ? 'opacity-80' : ''}`}
      >
        <div className="flex items-end gap-2">
          <textarea
            data-k="composer-input"
            ref={textareaRef}
            rows={1}
            aria-label="Message"
            aria-invalid={textInvalid}
            aria-describedby={error ? 'composer-error' : undefined}
            enterKeyHint="send"
            maxLength={maxLength ?? undefined}
            value={draft}
            disabled={unavailable}
            onChange={(event) => setDraft(event.target.value)}
            onKeyDown={handleKeyDown}
            placeholder="Message Sky…"
            className="scroll-thin field-sizing-content max-h-40 min-h-9 min-w-0 flex-1 resize-none bg-transparent px-4 py-1.5 text-[0.93rem] leading-relaxed text-ink outline-none placeholder:text-muted disabled:cursor-not-allowed disabled:opacity-60"
          />
          <Button
            data-k="composer-send"
            type="submit"
            variant="primary"
            size="icon"
            shape="soft"
            aria-label="Send message"
            disabled={unavailable}
          >
            <Send size={16} strokeWidth={2.2} aria-hidden="true" />
          </Button>
        </div>
        {error && (
          <div className="px-4 pb-0.5 pt-1">
            <p
              data-k="composer-error"
              id="composer-error"
              role="alert"
              className="flex min-w-0 items-start gap-1.5 text-xs font-semibold text-ink"
            >
              <CircleAlert size={14} strokeWidth={2.2} aria-hidden="true" className="mt-px shrink-0" />
              <span className="min-w-0 break-words">{error.message}</span>
            </p>
          </div>
        )}
      </div>
    </form>
  )
}
