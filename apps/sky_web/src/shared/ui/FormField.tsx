import type { ReactNode } from 'react'

export interface FormFieldProps {
  label: string
  htmlFor: string
  error?: string | null
  children: ReactNode
}

export function FormField({ label, htmlFor, error, children }: FormFieldProps) {
  return (
    <div className="space-y-1.5">
      <label htmlFor={htmlFor} className="block text-xs font-medium text-muted">
        {label}
      </label>
      {children}
      {error && (
        <p role="alert" className="text-xs font-semibold text-ink">
          {error}
        </p>
      )}
    </div>
  )
}
