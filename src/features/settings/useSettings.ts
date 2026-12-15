import { useCallback, useState } from 'react'

const API_KEY_STORAGE = 'sky.apiKey'

function read() {
  try {
    return localStorage.getItem(API_KEY_STORAGE) ?? ''
  } catch {
    return ''
  }
}

export function useSettings() {
  const [apiKey, setApiKeyState] = useState(read)

  const setApiKey = useCallback((value: string) => {
    setApiKeyState(value)
    try {
      if (value) localStorage.setItem(API_KEY_STORAGE, value)
      else localStorage.removeItem(API_KEY_STORAGE)
    } catch {}
  }, [])

  return { apiKey, setApiKey }
}
