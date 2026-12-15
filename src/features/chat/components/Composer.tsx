import { useEffect, useRef, useState, type FormEvent, type KeyboardEvent } from 'react'
import { ArrowUp } from 'lucide-react'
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
    <form
      onSubmit={(event) => void submit(event)}
      className="absolute bottom-4 left-1/2 z-20 w-[calc(100%-1.5rem)] max-w-7xl -translate-x-1/2 sm:bottom-6 sm:w-[calc(100%-3rem)]"
    >
      <div
        className={`rounded-[28px] bg-surface-2 p-2 shadow-float ring-1 ring-white/[0.06] transition-shadow ${
          textInvalid
            ? 'ring-ink/45'
            : 'focus-within:ring-ink/20 focus-within:shadow-[0_14px_32px_rgba(0,0,0,0.55),0_4px_10px_rgba(0,0,0,0.35),0_0_0_4px_rgba(237,237,237,0.06)]'
        } ${unavailable ? 'opacity-80' : ''}`}
      >
        <div className="flex items-end gap-2">
          <textarea
            ref={textareaRef}
            rows={1}
            aria-label="Message"
            aria-invalid={textInvalid}
            aria-describedby={error ? 'composer-error' : undefined}
            maxLength={maxLength ?? undefined}
            value={draft}
            disabled={unavailable}
            onChange={(event) => setDraft(event.target.value)}
            onKeyDown={handleKeyDown}
            placeholder="Message Sky…"
            className="composer-scroll field-sizing-content max-h-40 min-h-12 min-w-0 flex-1 resize-none bg-transparent px-4 py-3 text-[0.95rem] leading-relaxed text-ink outline-none placeholder:text-muted/65 disabled:cursor-not-allowed disabled:opacity-60"
          />
          <Button
            type="submit"
            variant="primary"
            size="icon"
            aria-label="Send message"
            disabled={unavailable}
            className="rounded-full"
          >
            <ArrowUp size={19} strokeWidth={2.4} />
          </Button>
        </div>
        <div className="flex min-h-5 items-center justify-between gap-3 px-4 pb-0.5 pt-0.5">
          {error ? (
            <p id="composer-error" role="alert" className="text-xs font-semibold text-ink">
              {error.message}
            </p>
          ) : (
            <p className="text-[0.7rem] font-medium text-muted">
              Enter to send · Shift + Enter for a new line
            </p>
          )}
          {maxLength !== null && (
            <span className="shrink-0 text-[0.68rem] font-medium tabular-nums text-muted">
              {draft.length}/{maxLength}
            </span>
          )}
        </div>
      </div>
    </form>
  )
}
