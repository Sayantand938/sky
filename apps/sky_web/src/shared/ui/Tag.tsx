import type { HTMLAttributes } from 'react'

export interface TagProps extends HTMLAttributes<HTMLSpanElement> {}

export function Tag({ className = '', ...rest }: TagProps) {
  return (
    <span
      className={`inline-flex items-center rounded-full border border-line bg-surface-2 px-3 py-1.5 text-xs font-medium tabular-nums text-muted ${className}`}
      {...rest}
    />
  )
}
