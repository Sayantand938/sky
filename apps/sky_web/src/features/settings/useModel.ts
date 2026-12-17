import { useCallback, useEffect, useRef, useState } from 'react'
import { fetchSettings, updateModel } from './settingsApi'
import type { ChatModel } from './types'

export function useModel() {
  const [model, setModelState] = useState<ChatModel>('deepseekFlash')
  const modelRef = useRef(model)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    const controller = new AbortController()
    async function load() {
      try {
        const settings = await fetchSettings(controller.signal)
        if (controller.signal.aborted) return
        modelRef.current = settings.model
        setModelState(settings.model)
        setError(null)
      } catch {
        // Keep the default; the backend setting wins on the next load.
      }
    }
    void load()
    return () => controller.abort()
  }, [])

  const setModel = useCallback((next: ChatModel) => {
    const previous = modelRef.current
    modelRef.current = next
    setModelState(next)
    void updateModel(next)
      .then((saved) => {
        modelRef.current = saved.model
        setModelState(saved.model)
        setError(null)
      })
      .catch(() => {
        modelRef.current = previous
        setModelState(previous)
        setError('Could not save the model.')
      })
  }, [])

  return { model, setModel, error }
}
