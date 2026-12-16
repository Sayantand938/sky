import { useCallback, useState } from 'react'

/**
 * The API key is a secret: it stays in memory for this session and is sent
 * only to the local backend. It is never written to localStorage or any other
 * browser storage. Flutter persists it in flutter_secure_storage instead.
 */
export function useSettings() {
  const [apiKey, setApiKeyState] = useState('')
  const setApiKey = useCallback((value: string) => {
    setApiKeyState(value)
  }, [])
  return { apiKey, setApiKey }
}
