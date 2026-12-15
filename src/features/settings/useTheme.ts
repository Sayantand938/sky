import { useCallback, useEffect, useState } from 'react'
import { STORAGE_KEYS } from '../../config/app'

export type ThemePreference = 'system' | 'light' | 'dark'
type ResolvedTheme = 'light' | 'dark'

const STORAGE_KEY = STORAGE_KEYS.theme
const LIGHT_QUERY = '(prefers-color-scheme: light)'

function readPreference(): ThemePreference {
  try {
    const value = window.localStorage.getItem(STORAGE_KEY)
    if (value === 'system' || value === 'light' || value === 'dark') return value
  } catch {
    // Storage can be unavailable (private mode, blocked cookies).
  }
  return 'system'
}

function readSystemTheme(): ResolvedTheme {
  return window.matchMedia(LIGHT_QUERY).matches ? 'light' : 'dark'
}

export function useTheme() {
  const [preference, setPreferenceState] = useState<ThemePreference>(readPreference)
  const [systemTheme, setSystemTheme] = useState<ResolvedTheme>(readSystemTheme)

  useEffect(() => {
    const media = window.matchMedia(LIGHT_QUERY)
    const handleChange = () => setSystemTheme(media.matches ? 'light' : 'dark')
    media.addEventListener('change', handleChange)
    return () => media.removeEventListener('change', handleChange)
  }, [])

  const resolved: ResolvedTheme = preference === 'system' ? systemTheme : preference

  useEffect(() => {
    document.documentElement.dataset.theme = resolved
    document
      .querySelector('meta[name="theme-color"]')
      ?.setAttribute('content', resolved === 'light' ? '#f2f4f6' : '#0b0c0e')
  }, [resolved])

  const setPreference = useCallback((next: ThemePreference) => {
    setPreferenceState(next)
    try {
      window.localStorage.setItem(STORAGE_KEY, next)
    } catch {
      // The choice still applies for this session.
    }
  }, [])

  return { preference, resolved, setPreference }
}
