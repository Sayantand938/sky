import type { ButtonHTMLAttributes } from 'react'

const VARIANTS = {
  primary:
    'bg-primary text-on-primary shadow-elevation-1 hover:bg-white',
  secondary:
    'bg-surface-3 text-ink hover:bg-[#323232]',
  ghost: 'bg-transparent text-ink hover:bg-white/[0.06]',
}
const SIZES = {
  md: 'min-h-10 px-5 text-sm',
  sm: 'min-h-9 px-4 text-xs',
  icon: 'h-12 w-12 p-0 text-base',
}

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: keyof typeof VARIANTS
  size?: keyof typeof SIZES
}

export function Button({
  variant = 'secondary',
  size = 'md',
  className = '',
  ...rest
}: ButtonProps) {
  return (
    <button
      type="button"
      className={`pressable inline-flex shrink-0 items-center justify-center gap-2 rounded-full font-medium disabled:cursor-not-allowed disabled:opacity-40 ${VARIANTS[variant]} ${SIZES[size]} ${className}`}
      {...rest}
    />
  )
}
