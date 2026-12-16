import { useEffect, useRef, useState, type FormEvent } from 'react'
import { ArrowLeft, Eye, EyeOff, Lock, Monitor, Moon, Sun } from 'lucide-react'
import { THEMES } from '../../../config/themes.gen'
import { Button } from '../../../shared/ui/Button'
import { Panel } from '../../../shared/ui/Panel'
import { Skeleton } from '../../../shared/ui/Skeleton'
import type { ThemePreference } from '../types'

const THEME_OPTIONS: {
  value: ThemePreference
  label: string
  icon: typeof Monitor
}[] = [
  { value: 'system', label: 'System', icon: Monitor },
  ...[...THEMES]
    .sort((a, b) => Number(a.dark) - Number(b.dark))
    .map((theme) => ({
      value: theme.id as ThemePreference,
      label: theme.label,
      icon: theme.dark ? Moon : Sun,
    })),
]

const SHORTCUTS = [
  { label: 'Send message', keys: 'Enter' },
  { label: 'Add a line', keys: 'Shift + Enter' },
  { label: 'Start a new chat', keys: '/new' },
]

export interface SettingsScreenProps {
  theme: ThemePreference
  onThemeChange: (theme: ThemePreference) => void
  themeLoading: boolean
  themeError: string | null
  onRetryTheme: () => void
  apiKey: string
  onApiKeyChange: (apiKey: string) => void
  defaultModel: string
  defaultModelName: string
  onBack: () => void
}

export function SettingsScreen({
  theme,
  onThemeChange,
  themeLoading,
  themeError,
  onRetryTheme,
  apiKey,
  onApiKeyChange,
  defaultModel,
  defaultModelName,
  onBack,
}: SettingsScreenProps) {
  const selectedIndex = THEME_OPTIONS.findIndex((option) => option.value === theme)
  const headingRef = useRef<HTMLHeadingElement>(null)
  const previousFocus = useRef<HTMLElement | null>(null)
  const [keyDraft, setKeyDraft] = useState(apiKey)
  const [showKey, setShowKey] = useState(false)
  const trimmedDraft = keyDraft.trim()
  const keyDirty = trimmedDraft !== apiKey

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

  const saveKey = (event: FormEvent) => {
    event.preventDefault()
    if (!keyDirty) return
    setKeyDraft(trimmedDraft)
    onApiKeyChange(trimmedDraft)
  }

  const appearanceControl = themeError ? (
    <div
      role="alert"
      className="mt-4 sm:mt-0 sm:w-[19.5rem] sm:shrink-0"
    >
      <p className="text-xs leading-relaxed text-muted">{themeError}</p>
      <Button className="mt-2" onClick={onRetryTheme}>
        Retry
      </Button>
    </div>
  ) : themeLoading ? (
    <Skeleton className="mt-4 h-[50px] w-full rounded-full sm:mt-0 sm:w-[19.5rem] sm:shrink-0" />
  ) : (
    <div
      role="radiogroup"
      aria-labelledby="appearance-title"
      className="relative mt-4 grid grid-cols-3 rounded-full border border-line/85 bg-surface-3/62 p-1 sm:mt-0 sm:w-[19.5rem] sm:shrink-0 [[data-theme=light]_&]:bg-surface-3"
    >
      <span
        aria-hidden="true"
        className="border border-line-strong bg-surface-3 shadow-elevation-1 pointer-events-none absolute inset-y-1 left-1 w-[calc((100%_-_0.5rem)/3)] rounded-full transition-transform duration-200 ease-out [[data-theme=light]_&]:border-line [[data-theme=light]_&]:bg-surface-2"
        style={{ transform: `translateX(${selectedIndex * 100}%)` }}
      />
      {THEME_OPTIONS.map(({ value, label, icon: Icon }) => {
        const selected = value === theme
        return (
          <label
            key={value}
            className={`focus-ring-within pressable relative z-10 flex min-h-10 cursor-pointer items-center justify-center gap-1.5 rounded-full px-2 py-2 text-xs font-medium transition-colors duration-150 ${
              selected ? 'text-ink' : 'text-muted hover:text-ink'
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
  )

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

      <main className="scroll-thin page-enter min-h-0 flex-1 overflow-y-auto px-4 py-6 sm:px-6 sm:py-8">
        <div className="mx-auto w-full max-w-2xl space-y-4">
          <Panel
            as="section"
            aria-labelledby="appearance-title"
            className="p-4 sm:p-5"
          >
            <div className="sm:flex sm:items-center sm:justify-between sm:gap-6">
              <div className="sm:max-w-[17rem]">
                <h2 id="appearance-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
                  Appearance
                </h2>
                <p className="mt-1 text-xs leading-relaxed text-muted">
                  {theme === 'system'
                    ? 'Follows your device theme.'
                    : theme === 'light'
                      ? 'Always uses the light theme.'
                      : 'Always uses the dark theme.'}
                </p>
              </div>
              {appearanceControl}
            </div>
          </Panel>

          <Panel
            as="section"
            aria-labelledby="model-title"
            className="p-4 sm:p-5"
          >
            <div className="sm:flex sm:items-center sm:justify-between sm:gap-6">
              <div className="sm:max-w-[17rem]">
                <h2 id="model-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
                  Model
                </h2>
                <p className="mt-1 text-xs leading-relaxed text-muted">
                  Sky uses the default DeepSeek model. Model switching is coming later.
                </p>
              </div>
              <div
                aria-label="Current model"
                className="mt-4 flex h-11 items-center justify-between gap-3 rounded-full border border-line bg-surface-3/60 px-4 text-sm font-medium text-ink sm:mt-0 sm:w-[19.5rem] sm:shrink-0"
              >
                <span className="truncate">{defaultModelName || defaultModel}</span>
                <Lock size={14} strokeWidth={2} aria-hidden="true" className="shrink-0 text-muted" />
              </div>
            </div>
          </Panel>

          <Panel
            as="section"
            aria-labelledby="api-key-title"
            className="p-4 sm:p-5"
          >
            <h2 id="api-key-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
              OpenCode Go API key
            </h2>
            <p className="mt-1 max-w-xl text-xs leading-relaxed text-muted">
              Stored only in this browser and sent to your local backend. Leave it empty to
              use the OpenCode login on this machine.
            </p>
            <form onSubmit={saveKey} className="mt-4 flex items-center gap-2">
              <div className="relative min-w-0 flex-1">
                <input
                  type={showKey ? 'text' : 'password'}
                  aria-label="OpenCode Go API key"
                  value={keyDraft}
                  onChange={(event) => setKeyDraft(event.target.value)}
                  placeholder="Paste your OpenCode API key"
                  autoComplete="off"
                  spellCheck={false}
                  className="h-11 w-full rounded-full border border-line bg-surface-2 pl-4 pr-11 text-sm text-ink outline-none transition-colors placeholder:text-muted focus:border-line-strong"
                />
                <button
                  type="button"
                  aria-label={showKey ? 'Hide API key' : 'Show API key'}
                  onClick={() => setShowKey((value) => !value)}
                  className="pressable absolute right-1 top-1/2 grid h-9 w-9 -translate-y-1/2 place-items-center rounded-full text-muted hover:bg-ink/[0.06] hover:text-ink"
                >
                  {showKey ? (
                    <EyeOff size={16} strokeWidth={2} aria-hidden="true" />
                  ) : (
                    <Eye size={16} strokeWidth={2} aria-hidden="true" />
                  )}
                </button>
              </div>
              <Button type="submit" variant="secondary" disabled={!keyDirty}>
                Save
              </Button>
            </form>
            {apiKey && !keyDirty && (
              <p className="mt-2 text-xs text-muted">API key saved on this device.</p>
            )}
          </Panel>

          <Panel
            as="section"
            aria-labelledby="shortcuts-title"
            className="p-4 sm:p-5"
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
          </Panel>

          <p className="px-1 pt-1 text-xs leading-relaxed text-muted">
            Messages stay on this machine.
          </p>
        </div>
      </main>
    </div>
  )
}
