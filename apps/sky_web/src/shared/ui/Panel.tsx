import type { ElementType, HTMLAttributes } from 'react'

export interface PanelProps extends HTMLAttributes<HTMLElement> {
  as?: ElementType
}

export function Panel({ as: Tag = 'div', className = '', ...rest }: PanelProps) {
  return (
    <Tag
      className={`rounded-2xl border border-line bg-surface-2 ${className}`}
      {...rest}
    />
  )
}
