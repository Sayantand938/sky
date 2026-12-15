import type { MessageRole } from './types'

const timeFormat = new Intl.DateTimeFormat(undefined, {
  hour: 'numeric',
  minute: '2-digit',
})

export function formatMessageTime(iso: string) {
  const date = new Date(iso)
  return Number.isNaN(date.getTime()) ? '' : timeFormat.format(date)
}

export function messageCountLabel(total: number) {
  return total === 1 ? '1 message' : `${total} messages`
}

export function messageAuthorLabel(role: MessageRole) {
  return role === 'bot' ? 'Sky' : 'You'
}
