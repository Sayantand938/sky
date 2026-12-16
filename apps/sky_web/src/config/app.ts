export const APP_NAME = 'Sky'
export const APP_TITLE = 'Ping / Pong'

/** Single place for frontend runtime configuration and shared app constants. */
export const API_BASE = import.meta.env.VITE_API_BASE_URL ?? '/api'
export const BACKEND_UNREACHABLE =
  'Could not reach the backend. Start it with npm run server, then retry.'

export const STORAGE_KEYS = {
  apiKey: 'sky.apiKey',
  theme: 'sky.theme',
} as const
