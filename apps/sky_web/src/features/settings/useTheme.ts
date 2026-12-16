import { useCallback, useEffect, useRef, useState } from 'react'
import { STORAGE_KEYS } from '../../config/app'
import { DEFAULT_THEME, type ThemeId } from '../../config/themes.gen'
import { BACKEND_UNREACHABLE } from '../../shared/api'
import { fetchSettings, updateTheme } from './settingsApi'
import { THEME_PREFERENCE_VALUES } from './types'
import type { ThemePreference } from './types'

export type { ThemePreference } from './types'

type ResolvedTheme = ThemeId

const STORAGE_KEY = STORAGE_KEYS.theme
const LIGHT_QUERY = '(prefers-color-scheme: light)'

function readCached(): ThemePreference {
  try {
    const value = window.localStorage.getItem(STORAGE_KEY)
    if (
      value !== null &&
      (THEME_PREFERENCE_VALUES as readonly string[]).includes(value)
    ) {
      return value as ThemePreference
    }
  } catch {
    // Storage can be unavailable (private mode, blocked cookies).
  }
  return DEFAULT_THEME
}

function writeCache(value: ThemePreference) {
  try {
    window.localStorage.setItem(STORAGE_KEY, value)
  } catch {
    // The cache is best-effort; the backend setting is authoritative.
  }
}

function readSystemTheme(): ResolvedTheme {
  return window.matchMedia(LIGHT_QUERY).matches ? 'light' : 'dark'
}

export function useTheme() {
  const [preference, setPreferenceState] = useState<ThemePreference>(readCached)
  const preferenceRef = useRef(preference)
  const [systemTheme, setSystemTheme] = useState<ResolvedTheme>(readSystemTheme)
  const [isLoading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    const controller = new AbortController()
    async function load() {
      try {
        const settings = await fetchSettings(controller.signal)
        if (controller.signal.aborted) return
        preferenceRef.current = settings.theme
        setPreferenceState(settings.theme)
        writeCache(settings.theme)
        setLoadError(null)
      } catch {
        if (controller.signal.aborted) return
        // Keep the cached pre-paint preference, but show the unreachable state.
        setLoadError(BACKEND_UNREACHABLE)
      } finally {
        if (!controller.signal.aborted) setLoading(false)
      }
    }
    void load()
    return () => controller.abort()
  }, [version])

  useEffect(() => {
    const media = window.matchMedia(LIGHT_QUERY)
    const handleChange = () => setSystemTheme(media.matches ? 'light' : 'dark')
    media.addEventListener('change', handleChange)
    return () => media.removeEventListener('change', handleChange)
  }, [])

  const resolved: ResolvedTheme =
    preference === 'system' ? systemTheme : (preference as ResolvedTheme)

  useEffect(() => {
    document.documentElement.dataset.theme = resolved
    const canvas = getComputedStyle(document.documentElement)
      .getPropertyValue('--color-canvas')
      .trim()
    const meta = document.querySelector('meta[name="theme-color"]')
    if (meta && canvas) meta.setAttribute('content', canvas)
  }, [resolved])

  const retry = useCallback(() => {
    setLoading(true)
    setLoadError(null)
    setVersion((value) => value + 1)
  }, [])

  const setPreference = useCallback((next: ThemePreference) => {
    const previous = preferenceRef.current
    preferenceRef.current = next
    setPreferenceState(next)
    writeCache(next)
    void updateTheme(next)
      .then((saved) => {
        preferenceRef.current = saved.theme
        setPreferenceState(saved.theme)
        writeCache(saved.theme)
        setLoadError(null)
      })
      .catch(() => {
        // Backend refused or unreachable: revert and show the unreachable state.
        preferenceRef.current = previous
        setPreferenceState(previous)
        writeCache(previous)
        setLoadError(BACKEND_UNREACHABLE)
      })
  }, [])

  return { preference, resolved, setPreference, isLoading, loadError, retry }
}
