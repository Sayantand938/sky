import { useCallback, useEffect, useRef, useState } from 'react'
import { ApiError, BACKEND_UNREACHABLE } from '../../shared/api'
import { clearChat, fetchChat, fetchChatContract, sendChatMessage } from './chatApi'
import type { ChatContract, ChatList, ChatMessage, SendError } from './types'

const EMPTY_LIST: ChatList = { messages: [], totalMessages: 0 }

function toSendError(cause: unknown): SendError {
  return cause instanceof ApiError
    ? { message: cause.message, field: cause.field }
    : { message: BACKEND_UNREACHABLE }
}

export interface ChatOptions {
  apiKey?: string
}

export function useChat({ apiKey = '' }: ChatOptions = {}) {
  const [list, setList] = useState<ChatList>(EMPTY_LIST)
  const [contract, setContract] = useState<ChatContract | null>(null)
  const [isLoading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [isSending, setSending] = useState(false)
  const [sendError, setSendError] = useState<SendError | null>(null)
  const sendingRef = useRef(false)
  const pendingRef = useRef<{ text: string; id: string } | null>(null)

  useEffect(() => {
    const controller = new AbortController()
    async function load() {
      try {
        const [nextList, nextContract] = await Promise.all([
          fetchChat(controller.signal),
          fetchChatContract(controller.signal),
        ])
        if (controller.signal.aborted) return
        setList(nextList)
        setContract(nextContract)
        setLoadError(null)
      } catch {
        if (controller.signal.aborted) return
        setLoadError(BACKEND_UNREACHABLE)
      } finally {
        if (!controller.signal.aborted) setLoading(false)
      }
    }
    void load()
    return () => controller.abort()
  }, [version])

  const refresh = useCallback(() => {
    setLoading(true)
    setLoadError(null)
    setSendError(null)
    setVersion((value) => value + 1)
  }, [])

  const send = useCallback(async (text: string): Promise<boolean> => {
    if (sendingRef.current) return false
    sendingRef.current = true
    setSending(true)
    setSendError(null)
    const id =
      pendingRef.current?.text === text
        ? pendingRef.current.id
        : crypto.randomUUID()
    pendingRef.current = { text, id }
    const trimmed = text.trim()
    const optimistic: ChatMessage | null =
      trimmed === ''
        ? null
        : { id, role: 'user', text: trimmed, createdAt: new Date().toISOString() }
    if (optimistic) {
      setList((current) =>
        current.messages.some((message) => message.id === optimistic.id)
          ? current
          : { ...current, messages: [...current.messages, optimistic] },
      )
    }
    try {
      const sent = await sendChatMessage(id, text, { apiKey })
      pendingRef.current = null
      setList((current) => ({
        messages: current.messages.some((message) => message.id === sent.userMessage.id)
          ? current.messages.map((message) =>
              message.id === sent.userMessage.id ? sent.userMessage : message,
            )
          : [...current.messages, sent.userMessage],
        totalMessages: sent.totalMessages,
      }))
      setList((current) => ({
        messages: current.messages.some((message) => message.id === sent.replyMessage.id)
          ? current.messages
          : [...current.messages, sent.replyMessage],
        totalMessages: sent.totalMessages,
      }))
      return true
    } catch (cause) {
      if (optimistic) {
        setList((current) => ({
          ...current,
          messages: current.messages.filter((message) => message.id !== optimistic.id),
        }))
      }
      setSendError(toSendError(cause))
      return false
    } finally {
      sendingRef.current = false
      setSending(false)
    }
  }, [apiKey])

  const newChat = useCallback(async (): Promise<boolean> => {
    if (sendingRef.current) return false
    sendingRef.current = true
    setSending(true)
    setSendError(null)
    try {
      const cleared = await clearChat()
      pendingRef.current = null
      setList(cleared)
      return true
    } catch (cause) {
      setSendError(toSendError(cause))
      return false
    } finally {
      sendingRef.current = false
      setSending(false)
    }
  }, [])

  return {
    messages: list.messages,
    totalMessages: list.totalMessages,
    contract,
    isLoading,
    loadError,
    isSending,
    sendError,
    refresh,
    send,
    newChat,
  }
}
