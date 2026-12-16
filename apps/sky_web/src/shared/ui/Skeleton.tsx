import type { HTMLAttributes } from 'react'

export interface SkeletonProps extends HTMLAttributes<HTMLDivElement> {}

export function Skeleton({ className = '', ...rest }: SkeletonProps) {
  return <div aria-hidden="true" className={`skeleton-pulse ${className}`} {...rest} />
}
