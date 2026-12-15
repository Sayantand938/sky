import type { ButtonHTMLAttributes } from 'react'

const VARIANTS = {
  primary:
    'bg-primary text-on-primary shadow-elevation-1 hover:bg-primary-hover disabled:shadow-none',
  secondary:
    'bg-surface-3 text-ink shadow-elevation-1 hover:bg-surface-3-hover disabled:shadow-none',
  ghost: 'bg-transparent text-muted hover:bg-ink/[0.06] hover:text-ink',
}
const SIZES = {
  md: 'min-h-11 px-5 text-[0.82rem]',
  sm: 'min-h-10 px-4 text-xs',
  icon: 'h-9 w-9 p-0 text-base',
  iconSm: 'h-11 w-11 p-0 text-base',
}
const SHAPES = {
  pill: 'rounded-full',
  soft: 'rounded-[8px]',
}

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: keyof typeof VARIANTS
  size?: keyof typeof SIZES
  shape?: keyof typeof SHAPES
}

export function Button({
  variant = 'secondary',
  size = 'md',
  shape = 'pill',
  className = '',
  ...rest
}: ButtonProps) {
  return (
    <button
      type="button"
      className={`pressable inline-flex shrink-0 cursor-pointer items-center justify-center gap-2 font-medium disabled:cursor-not-allowed disabled:opacity-40 ${SHAPES[shape]} ${VARIANTS[variant]} ${SIZES[size]} ${className}`}
      {...rest}
    />
  )
}
