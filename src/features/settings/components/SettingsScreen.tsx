import { useEffect, useRef } from 'react'
import { ArrowLeft, Monitor, Moon, Sun } from 'lucide-react'
import { Button } from '../../../shared/ui/Button'
import type { ThemePreference } from '../useTheme'

const THEME_OPTIONS: {
  value: ThemePreference
  label: string
  icon: typeof Monitor
}[] = [
  { value: 'system', label: 'System', icon: Monitor },
  { value: 'light', label: 'Light', icon: Sun },
  { value: 'dark', label: 'Dark', icon: Moon },
]

const SHORTCUTS = [
  { label: 'Send message', keys: 'Enter' },
  { label: 'Add a line', keys: 'Shift + Enter' },
  { label: 'Start a new chat', keys: '/new' },
]

interface SettingsScreenProps {
  theme: ThemePreference
  onThemeChange: (theme: ThemePreference) => void
  onBack: () => void
}

export function SettingsScreen({ theme, onThemeChange, onBack }: SettingsScreenProps) {
  const headingRef = useRef<HTMLHeadingElement>(null)
  const previousFocus = useRef<HTMLElement | null>(null)

  useEffect(() => {
    previousFocus.current =
      document.activeElement instanceof HTMLElement ? document.activeElement : null
    headingRef.current?.focus()

    function handleKeyDown(event: KeyboardEvent) {
      if (event.key !== 'Escape') return
      event.preventDefault()
      onBack()
    }

    document.addEventListener('keydown', handleKeyDown)
    return () => {
      document.removeEventListener('keydown', handleKeyDown)
      const previous = previousFocus.current
      requestAnimationFrame(() => previous?.focus())
    }
  }, [onBack])

  return (
    <div className="material-surface flex h-dvh w-full flex-col overflow-hidden text-ink">
      <header className="z-20 shrink-0 border-b border-line/70 bg-canvas/80 px-4 pt-[env(safe-area-inset-top)] backdrop-blur-xl sm:px-6">
        <div className="mx-auto flex h-16 w-full max-w-2xl items-center gap-2">
          <Button variant="ghost" size="iconSm" aria-label="Back to chat" onClick={onBack}>
            <ArrowLeft size={19} strokeWidth={2} aria-hidden="true" />
          </Button>
          <h1
            ref={headingRef}
            tabIndex={-1}
            className="truncate pl-1 text-base font-semibold leading-none tracking-[-0.01em] outline-none"
          >
            Settings
          </h1>
        </div>
      </header>

      <main className="chat-scroll page-enter min-h-0 flex-1 overflow-y-auto px-4 py-6 sm:px-6 sm:py-8">
        <div className="mx-auto w-full max-w-2xl space-y-4">
          <section
            aria-labelledby="appearance-title"
            className="rounded-2xl border border-line bg-surface-2 p-4 sm:p-5"
          >
            <div className="sm:flex sm:items-center sm:justify-between sm:gap-6">
              <div className="sm:max-w-[17rem]">
                <h2 id="appearance-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
                  Appearance
                </h2>
                <p className="mt-1 text-xs leading-relaxed text-muted">
                  {theme === 'system'
                    ? 'Follows your device appearance automatically.'
                    : theme === 'light'
                      ? 'Always use the light appearance.'
                      : 'Always use the dark appearance.'}
                </p>
              </div>
              <div
                role="radiogroup"
                aria-labelledby="appearance-title"
                className="mt-4 grid grid-cols-3 gap-1 rounded-2xl bg-surface-3 p-1 sm:mt-0 sm:w-[19.5rem] sm:shrink-0"
              >
                {THEME_OPTIONS.map(({ value, label, icon: Icon }) => {
                  const selected = value === theme
                  return (
                    <label
                      key={value}
                      className={`focus-ring-within pressable flex min-h-11 cursor-pointer items-center justify-center gap-1.5 rounded-xl px-2 py-2.5 text-xs font-medium ${
                        selected
                          ? 'bg-primary text-on-primary shadow-elevation-1'
                          : 'text-muted hover:bg-ink/[0.05] hover:text-ink'
                      }`}
                    >
                      <input
                        type="radio"
                        name="theme"
                        value={value}
                        checked={selected}
                        onChange={() => onThemeChange(value)}
                        className="sr-only"
                      />
                      <Icon size={15} strokeWidth={2} aria-hidden="true" />
                      {label}
                    </label>
                  )
                })}
              </div>
            </div>
          </section>

          <section
            aria-labelledby="shortcuts-title"
            className="rounded-2xl border border-line bg-surface-2 p-4 sm:p-5"
          >
            <h2 id="shortcuts-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
              Shortcuts
            </h2>
            <p className="mt-1 text-xs leading-relaxed text-muted">
              Keyboard controls and commands for the conversation.
            </p>
            <dl className="mt-4 divide-y divide-line border-t border-line">
              {SHORTCUTS.map(({ label, keys }) => (
                <div key={label} className="flex items-center justify-between gap-4 py-3">
                  <dt className="text-xs font-medium text-muted">{label}</dt>
                  <dd className="shrink-0">
                    <kbd className="rounded-md border border-line bg-surface-3 px-2 py-1 text-xs font-medium text-ink">
                      {keys}
                    </kbd>
                  </dd>
                </div>
              ))}
            </dl>
          </section>

          <p className="px-1 pt-1 text-xs leading-relaxed text-muted">
            Messages stay on this machine.
          </p>
        </div>
      </main>
    </div>
  )
}
