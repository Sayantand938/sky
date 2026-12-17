import { getJson, patchJson } from '../../shared/api'
import { CHAT_MODEL_VALUES, THEME_PREFERENCE_VALUES } from './types'
import type { AppSettings, ChatModel, ThemePreference } from './types'

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function asSettings(payload: unknown): AppSettings {
  if (!isRecord(payload) || typeof payload.theme !== 'string') {
    throw new Error('Malformed settings')
  }
  if (!(THEME_PREFERENCE_VALUES as readonly string[]).includes(payload.theme)) {
    throw new Error('Malformed settings')
  }
  const model =
    typeof payload.model === 'string' &&
    (CHAT_MODEL_VALUES as readonly string[]).includes(payload.model)
      ? (payload.model as ChatModel)
      : 'deepseekFlash'
  return { theme: payload.theme as ThemePreference, model }
}

export async function fetchSettings(signal?: AbortSignal): Promise<AppSettings> {
  return asSettings(await getJson('/settings', signal))
}

export async function updateModel(
  model: ChatModel,
  signal?: AbortSignal,
): Promise<AppSettings> {
  return asSettings(await patchJson('/settings', { model }, signal))
}

export async function updateTheme(
  theme: ThemePreference,
  signal?: AbortSignal,
): Promise<AppSettings> {
  return asSettings(await patchJson('/settings', { theme }, signal))
}
