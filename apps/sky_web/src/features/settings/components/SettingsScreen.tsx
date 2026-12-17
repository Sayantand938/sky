import { useEffect, useRef, useState, type FormEvent } from 'react'
import { ArrowLeft, Check, ChevronDown, Eye, EyeOff, Monitor, Moon, Sun } from 'lucide-react'
import { THEMES } from '../../../config/themes.gen'
import { Button } from '../../../shared/ui/Button'
import { Panel } from '../../../shared/ui/Panel'
import { Skeleton } from '../../../shared/ui/Skeleton'
import type { ChatModel, ThemePreference } from '../types'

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

const MODEL_OPTIONS: {
  value: ChatModel
  label: string
  semanticsLabel: string
}[] = [
  {
    value: 'deepseekFlash',
    label: 'DeepSeek \u00b7 High',
    semanticsLabel: 'DeepSeek V4.1 Flash 1214, high reasoning',
  },
  {
    value: 'museEmber',
    label: 'Muse Ember \u00b7 XHigh',
    semanticsLabel: 'Muse Ember 1.1, xhigh reasoning',
  },
]

export interface SettingsScreenProps {
  theme: ThemePreference
  onThemeChange: (theme: ThemePreference) => void
  themeLoading: boolean
  themeError: string | null
  onRetryTheme: () => void
  apiKey: string
  onApiKeyChange: (apiKey: string) => void
  model: ChatModel
  onModelChange: (model: ChatModel) => void
  modelError?: string | null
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
  model,
  onModelChange,
  modelError,
  onBack,
}: SettingsScreenProps) {
  const selectedIndex = THEME_OPTIONS.findIndex((option) => option.value === theme)
  const headingRef = useRef<HTMLHeadingElement>(null)
  const previousFocus = useRef<HTMLElement | null>(null)
  const [keyDraft, setKeyDraft] = useState(apiKey)
  const [showKey, setShowKey] = useState(false)
  const [modelOpen, setModelOpen] = useState(false)
  const selectedModel =
    MODEL_OPTIONS.find((option) => option.value === model) ?? MODEL_OPTIONS[0]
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
      data-k="settings-theme-error"
      role="alert"
      className="mt-4 sm:mt-0 sm:w-[19.5rem] sm:shrink-0"
    >
      <p data-k="settings-theme-error-copy" className="text-xs leading-relaxed text-muted">{themeError}</p>
      <Button data-k="settings-theme-retry" className="mt-2" onClick={onRetryTheme}>
        Retry
      </Button>
    </div>
  ) : themeLoading ? (
    <Skeleton data-k="settings-theme-loading" className="mt-4 h-[50px] w-full rounded-full sm:mt-0 sm:w-[19.5rem] sm:shrink-0" />
  ) : (
    <div
      data-k="settings-theme-switcher"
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
            data-k={`theme-option-${value}`}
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
      <header data-k="settings-header" className="z-20 shrink-0 border-b border-line/70 bg-canvas/80 px-4 pt-[env(safe-area-inset-top)] backdrop-blur-xl sm:px-6">
        <div className="mx-auto flex h-16 w-full max-w-2xl items-center gap-2">
          <Button data-k="settings-back" variant="ghost" size="iconSm" aria-label="Back to chat" onClick={onBack}>
            <ArrowLeft size={19} strokeWidth={2} aria-hidden="true" />
          </Button>
          <h1
            data-k="settings-heading-focus"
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
            data-k="settings-appearance-card"
            as="section"
            aria-labelledby="appearance-title"
            className="p-4 sm:p-5"
          >
            <div className="sm:flex sm:items-center sm:justify-between sm:gap-6">
              <div className="sm:max-w-[17rem]">
                <h2 data-k="h2-appearance" id="appearance-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
                  Appearance
                </h2>
                <p data-k="desc-appearance" className="mt-1 text-xs leading-relaxed text-muted">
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
            data-k="settings-model-card"
            as="section"
            aria-labelledby="model-title"
            className="p-4 sm:p-5"
          >
            <div className="sm:flex sm:items-center sm:justify-between sm:gap-6">
              <div className="sm:max-w-[17rem]">
                <h2 data-k="h2-model" id="model-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
                  Model
                </h2>
                <p data-k="desc-model" className="mt-1 text-xs leading-relaxed text-muted">
                  Sky uses DeepSeek or Muse Ember for replies. Switch freely here.
                </p>
                {modelError && (
                  <p
                    data-k="settings-model-error-copy"
                    role="alert"
                    className="mt-1 text-xs leading-relaxed text-muted"
                  >
                    {modelError}
                  </p>
                )}
              </div>
              <div className="mt-4 sm:mt-0 sm:w-[19.5rem] sm:shrink-0">
                <button
                  type="button"
                  data-k="settings-model-dropdown"
                  aria-haspopup="listbox"
                  aria-expanded={modelOpen}
                  aria-label={`Model: ${selectedModel.semanticsLabel}`}
                  onClick={() => setModelOpen((value) => !value)}
                  className="flex h-11 w-full items-center justify-between gap-3 rounded-full border border-line bg-surface-3/60 px-4 text-sm font-medium text-ink"
                >
                  <span className="truncate">{selectedModel.label}</span>
                  <ChevronDown
                    size={16}
                    strokeWidth={2}
                    aria-hidden="true"
                    className={`shrink-0 text-muted transition-transform duration-150 ${modelOpen ? 'rotate-180' : ''}`}
                  />
                </button>
                {modelOpen && (
                  <div
                    role="radiogroup"
                    aria-label="Model"
                    className="mt-2 overflow-hidden rounded-xl border border-line bg-surface-2"
                  >
                    {MODEL_OPTIONS.map((option, index) => {
                      const selected = option.value === model
                      return (
                        <button
                          key={option.value}
                          type="button"
                          role="radio"
                          aria-checked={selected}
                          aria-label={option.semanticsLabel}
                          data-k={`settings-model-${option.value}`}
                          onClick={() => {
                            onModelChange(option.value)
                            setModelOpen(false)
                          }}
                          className={`flex h-11 w-full items-center justify-between gap-3 px-4 text-sm ${
                            selected
                              ? 'bg-surface-3/60 font-semibold text-ink'
                              : 'font-medium text-muted hover:text-ink'
                          } ${index > 0 ? 'border-t border-line/60' : ''}`}
                        >
                          <span className="truncate">{option.label}</span>
                          {selected && (
                            <Check
                              size={16}
                              strokeWidth={2}
                              aria-hidden="true"
                              className="shrink-0"
                            />
                          )}
                        </button>
                      )
                    })}
                  </div>
                )}
              </div>
            </div>
          </Panel>

          <Panel
            data-k="settings-api-card"
            as="section"
            aria-labelledby="api-key-title"
            className="p-4 sm:p-5"
          >
            <h2 data-k="h2-api" id="api-key-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
              OpenCode Go API key
            </h2>
            <p data-k="desc-api" className="mt-1 max-w-xl text-xs leading-relaxed text-muted">
              Stored only in this browser and sent to your local backend. Leave it empty to
              use the OpenCode login on this machine.
            </p>
            <form onSubmit={saveKey} className="mt-4 flex items-center gap-2">
              <div className="relative min-w-0 flex-1">
                <input
                  data-k="settings-api-key-field"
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
                  data-k="settings-toggle-key"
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
              <Button data-k="settings-save-key" type="submit" variant="secondary" disabled={!keyDirty}>
                Save
              </Button>
            </form>
            {apiKey && !keyDirty && (
              <p className="mt-2 text-xs text-muted">API key saved on this device.</p>
            )}
          </Panel>

          <Panel
            data-k="settings-shortcuts-card"
            as="section"
            aria-labelledby="shortcuts-title"
            className="p-4 sm:p-5"
          >
            <h2 data-k="h2-shortcuts" id="shortcuts-title" className="text-[0.95rem] font-semibold tracking-[-0.01em]">
              Shortcuts
            </h2>
            <p data-k="desc-shortcuts" className="mt-1 text-xs leading-relaxed text-muted">
              Keyboard controls and commands for the conversation.
            </p>
            <dl data-k="settings-shortcuts-list" className="mt-4 divide-y divide-line border-t border-line">
              {SHORTCUTS.map(({ label, keys }, index) => (
                <div key={label} data-k={`settings-shortcut-row-${index}`} className="flex items-center justify-between gap-4 py-3">
                  <dt data-k={`dt${index}`} className="text-xs font-medium text-muted">{label}</dt>
                  <dd className="shrink-0">
                    <kbd data-k={`settings-shortcut-kbd-${index}`} className="rounded-md border border-line bg-surface-3 px-2 py-1 text-xs font-medium text-ink">
                      {keys}
                    </kbd>
                  </dd>
                </div>
              ))}
            </dl>
          </Panel>

          <p data-k="settings-footer" className="px-1 pt-1 text-xs leading-relaxed text-muted">
            Messages stay on this machine.
          </p>
        </div>
      </main>
    </div>
  )
}
