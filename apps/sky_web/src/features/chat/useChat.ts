import { useCallback, useEffect, useRef, useState } from 'react'
import { ApiError, BACKEND_UNREACHABLE } from '../../shared/api'
import {
  cancelAction as cancelActionApi,
  clearChat,
  confirmAction as confirmActionApi,
  fetchChat,
  fetchChatContract,
  sendChatMessage,
  sendMessageStream,
} from './chatApi'
import type {
  ActionResponse,
  ChatContract,
  ChatList,
  ChatMessage,
  SendError,
  SentExchange,
} from './types'

const EMPTY_LIST: ChatList = { messages: [], totalMessages: 0 }

function toSendError(cause: unknown): SendError {
  return cause instanceof ApiError
    ? { message: cause.message, field: cause.field }
    : { message: BACKEND_UNREACHABLE }
}

function mergeSentExchange(list: ChatList, sent: SentExchange): ChatList {
  const byId = new Map<string, ChatMessage>()
  for (const message of list.messages) byId.set(message.id, message)
  byId.set(sent.userMessage.id, sent.userMessage)
  byId.set(sent.replyMessage.id, sent.replyMessage)
  const messages = list.messages.map((message) => byId.get(message.id) ?? message)
  if (!list.messages.some((message) => message.id === sent.userMessage.id)) {
    messages.push(sent.userMessage)
  }
  if (!list.messages.some((message) => message.id === sent.replyMessage.id)) {
    messages.push(sent.replyMessage)
  }
  return { messages, totalMessages: sent.totalMessages }
}

function withoutMessage(list: ChatList, messageId: string): ChatList {
  return {
    ...list,
    messages: list.messages.filter((message) => message.id !== messageId),
  }
}

function removePending(list: ChatList, userId: string, replyId: string): ChatList {
  return {
    ...list,
    messages: list.messages.filter(
      (message) => message.id !== userId && message.id !== replyId,
    ),
  }
}

function applyAction(list: ChatList, response: ActionResponse): ChatList {
  const messages = list.messages.map((message) => {
    if (!message.actions?.some((action) => action.id === response.action.id)) {
      return message
    }
    return {
      ...message,
      actions: message.actions.map((action) =>
        action.id === response.action.id ? response.action : action,
      ),
    }
  })
  const message = response.message
  if (message && !messages.some((existing) => existing.id === message.id)) {
    messages.push(message)
  }
  return { messages, totalMessages: response.totalMessages }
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
  const [busyActionId, setBusyActionId] = useState<string | null>(null)
  const sendingRef = useRef(false)
  const actionBusyRef = useRef(false)
  const pendingRef = useRef<{ text: string; id: string } | null>(null)
  const streamTextRef = useRef('')
  const frameRef = useRef<number | null>(null)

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

  const cancelFrame = useCallback(() => {
    if (frameRef.current !== null) {
      cancelAnimationFrame(frameRef.current)
      frameRef.current = null
    }
  }, [])

  const setPendingText = useCallback((replyId: string, text: string) => {
    setList((current) => ({
      ...current,
      messages: current.messages.map((message) =>
        message.id === replyId ? { ...message, text } : message,
      ),
    }))
  }, [])

  const send = useCallback(
    async (text: string): Promise<boolean> => {
      if (sendingRef.current) return false
      sendingRef.current = true
      setSending(true)
      setSendError(null)
      const id =
        pendingRef.current?.text === text
          ? pendingRef.current.id
          : crypto.randomUUID()
      pendingRef.current = { text, id }
      // Client-only streaming placeholder; the server owns the real reply id.
      const replyId = `pending-reply-${id}`
      streamTextRef.current = ''
      const trimmed = text.trim()
      const optimisticUser: ChatMessage | null =
        trimmed === ''
          ? null
          : { id, role: 'user', text: trimmed, createdAt: new Date().toISOString() }
      const optimisticReply: ChatMessage | null =
        trimmed === ''
          ? null
          : { id: replyId, role: 'bot', text: '', createdAt: new Date().toISOString() }
      if (optimisticUser && optimisticReply) {
        setList((current) => {
          if (current.messages.some((message) => message.id === optimisticUser.id)) {
            return current
          }
          return {
            ...current,
            messages: [...current.messages, optimisticUser, optimisticReply],
          }
        })
      }

      let sawEvent = false
      let applied = false
      const cleanup = () => {
        cancelFrame()
        streamTextRef.current = ''
        setList((current) => removePending(current, id, replyId))
      }

      const applySent = (sent: SentExchange) => {
        applied = true
        pendingRef.current = null
        cancelFrame()
        setList((current) =>
          mergeSentExchange(withoutMessage(current, replyId), sent),
        )
      }

      try {
        await sendMessageStream(
          { id, text, apiKey },
          {
            onStatus: () => {
              sawEvent = true
            },
            onDelta: (delta) => {
              sawEvent = true
              streamTextRef.current += delta
              if (frameRef.current === null) {
                frameRef.current = requestAnimationFrame(() => {
                  frameRef.current = null
                  setPendingText(replyId, streamTextRef.current)
                })
              }
            },
            onReset: () => {
              sawEvent = true
              cancelFrame()
              streamTextRef.current = ''
              setPendingText(replyId, '')
            },
            onDone: (sent) => {
              sawEvent = true
              applySent(sent)
            },
            onError: (error) => {
              sawEvent = true
              cleanup()
              setSendError({ message: error.message, field: error.field })
            },
          },
        )
        return applied
      } catch (cause) {
        if (!sawEvent) {
          try {
            const sent = await sendChatMessage(id, text, { apiKey })
            applySent(sent)
            return true
          } catch (fallbackCause) {
            cleanup()
            setSendError(toSendError(fallbackCause))
            return false
          }
        }
        cleanup()
        setSendError(toSendError(cause))
        return false
      } finally {
        cancelFrame()
        sendingRef.current = false
        setSending(false)
      }
    },
    [apiKey, cancelFrame, setPendingText],
  )

  const runAction = useCallback(
    async (
      actionId: string,
      request: (id: string) => Promise<ActionResponse>,
    ): Promise<boolean> => {
      if (actionBusyRef.current) return false
      actionBusyRef.current = true
      setBusyActionId(actionId)
      setSendError(null)
      try {
        const response = await request(actionId)
        setList((current) => applyAction(current, response))
        return true
      } catch (cause) {
        setSendError(toSendError(cause))
        return false
      } finally {
        actionBusyRef.current = false
        setBusyActionId(null)
      }
    },
    [],
  )

  const confirmAction = useCallback(
    (actionId: string) => runAction(actionId, confirmActionApi),
    [runAction],
  )
  const cancelAction = useCallback(
    (actionId: string) => runAction(actionId, cancelActionApi),
    [runAction],
  )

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
    busyActionId,
    refresh,
    send,
    newChat,
    confirmAction,
    cancelAction,
  }
}
