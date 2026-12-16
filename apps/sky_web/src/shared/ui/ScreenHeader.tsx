import type { ReactNode } from 'react'

export interface ScreenHeaderProps {
  title: ReactNode
  subtitle?: ReactNode
  leading?: ReactNode
  trailing?: ReactNode
}

export function ScreenHeader({ title, subtitle, leading, trailing }: ScreenHeaderProps) {
  return (
    <header className="z-20 shrink-0 border-b border-line/70 bg-canvas/80 px-4 pt-[env(safe-area-inset-top)] backdrop-blur-xl sm:px-6">
      <div className="mx-auto flex h-16 w-full max-w-3xl items-center justify-between gap-3">
        <div className="flex min-w-0 items-center gap-3">
          {leading}
          <div className="min-w-0">
            <h1 className="truncate text-base font-semibold leading-none tracking-[-0.01em]">
              {title}
            </h1>
            {subtitle && <div className="mt-1.5">{subtitle}</div>}
          </div>
        </div>
        {trailing && <div className="flex shrink-0 items-center gap-1">{trailing}</div>}
      </div>
    </header>
  )
}
