import { useEffect, useRef, useState, type ReactNode } from 'react'
import { Button } from './Button'

export interface DialogShellProps {
  open: boolean
  title: string
  dirty?: boolean
  requestClose: () => void
  children: ReactNode
  actions?: ReactNode
}

/** One dialog primitive: backdrop, Escape, dirty discard confirm, first-field focus. */
export function DialogShell({
  open,
  title,
  dirty = false,
  requestClose,
  children,
  actions,
}: DialogShellProps) {
  const dialogRef = useRef<HTMLDivElement>(null)
  const [confirmDiscard, setConfirmDiscard] = useState(false)

  const close = () => {
    if (dirty && !confirmDiscard) {
      setConfirmDiscard(true)
      return
    }
    setConfirmDiscard(false)
    requestClose()
  }

  useEffect(() => {
    if (!open) return
    const first = dialogRef.current?.querySelector<HTMLElement>(
      'input, textarea, select, button, [tabindex]:not([tabindex="-1"])',
    )
    first?.focus()
  }, [open])

  useEffect(() => {
    if (!open) return
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return
      event.preventDefault()
      if (dirty && !confirmDiscard) {
        setConfirmDiscard(true)
      } else {
        setConfirmDiscard(false)
        requestClose()
      }
    }
    document.addEventListener('keydown', handleKeyDown)
    return () => document.removeEventListener('keydown', handleKeyDown)
  }, [open, dirty, confirmDiscard, requestClose])

  if (!open) return null
  return (
    <div
      className="fixed inset-0 z-50 grid place-items-center bg-canvas/70 p-4 backdrop-blur-sm"
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) close()
      }}
    >
      <div
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        className="w-full max-w-lg rounded-2xl border border-line bg-surface-2 p-5 shadow-float"
      >
        <h2 className="text-base font-semibold text-ink">{title}</h2>
        <div className="mt-4">{children}</div>
        {confirmDiscard && (
          <p role="alert" className="mt-3 text-xs font-semibold text-muted">
            Discard your changes?
          </p>
        )}
        <div className="mt-5 flex justify-end gap-2">
          {confirmDiscard ? (
            <>
              <Button
                onClick={() => setConfirmDiscard(false)}
              >
                Keep editing
              </Button>
              <Button
                variant="primary"
                onClick={() => {
                  setConfirmDiscard(false)
                  requestClose()
                }}
              >
                Discard
              </Button>
            </>
          ) : (
            <>
              <Button onClick={close}>Cancel</Button>
              {actions}
            </>
          )}
        </div>
      </div>
    </div>
  )
}
