import type { ReactNode } from 'react'

export interface NoticeToastProps {
  tone?: 'info' | 'danger'
  children: ReactNode
  action?: ReactNode
}

export function NoticeToast({ tone = 'info', children, action }: NoticeToastProps) {
  return (
    <div
      role={tone === 'danger' ? 'alert' : 'status'}
      className="flex items-center gap-3 rounded-2xl border border-line bg-panel px-4 py-3 text-sm text-ink shadow-elevation-2"
    >
      <div className="min-w-0 flex-1">{children}</div>
      {action}
    </div>
  )
}
