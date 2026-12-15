export const BACKEND_UNREACHABLE =
  'Could not reach the backend. Start it with npm run server, then retry.'

const BASE = import.meta.env.VITE_API_BASE_URL ?? '/api'

/** The server answered with a refusal. `field` names the input at fault. */
export class ApiError extends Error {
  readonly status: number
  readonly field?: string

  constructor(message: string, status: number, field?: string) {
    super(message)
    this.status = status
    this.field = field
  }
}

async function request(
  method: string,
  path: string,
  body?: unknown,
  signal?: AbortSignal,
  headers?: Record<string, string>,
) {
  let response: Response
  try {
    response = await fetch(BASE + path, {
      method,
      signal,
      headers: {
        ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
        ...headers,
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    })
  } catch (cause) {
    if (signal?.aborted) throw cause
    throw new Error(BACKEND_UNREACHABLE)
  }
  if (response.status === 204) return undefined
  const payload: unknown = await response.json().catch(() => undefined)
  if (response.ok) return payload
  const { error, field } = (payload ?? {}) as { error?: unknown; field?: unknown }
  if (typeof error !== 'string') throw new Error(BACKEND_UNREACHABLE)
  throw new ApiError(error, response.status, typeof field === 'string' ? field : undefined)
}

export const getJson = (
  path: string,
  signal?: AbortSignal,
  headers?: Record<string, string>,
) => request('GET', path, undefined, signal, headers)
export const postJson = (path: string, body: unknown) => request('POST', path, body)
export const deleteJson = (path: string) => request('DELETE', path)
