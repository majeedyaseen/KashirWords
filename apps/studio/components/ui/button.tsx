import { cva, type VariantProps } from "class-variance-authority";
import type { ButtonHTMLAttributes } from "react";

import { cn } from "@/lib/utils/cn";

import { Spinner } from "./spinner";

export const buttonVariants = cva(
  "inline-flex items-center justify-center gap-2 rounded-md font-medium transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-chinar-600 disabled:cursor-not-allowed disabled:opacity-60",
  {
    variants: {
      variant: {
        primary: "bg-ink-900 text-white hover:bg-ink-700",
        secondary: "border border-ink-300 bg-white text-ink-900 hover:bg-ink-50",
        danger: "bg-danger-700 text-white hover:bg-danger-800",
        ghost: "text-ink-700 hover:bg-ink-100",
      },
      size: {
        sm: "h-8 px-3 text-sm",
        md: "h-10 px-4 text-sm",
      },
    },
    defaultVariants: { variant: "primary", size: "md" },
  },
);

export interface ButtonProps
  extends ButtonHTMLAttributes<HTMLButtonElement>, VariantProps<typeof buttonVariants> {
  /** Shows a spinner, sets aria-busy and blocks further clicks. */
  loading?: boolean;
  /**
   * Marks a control whose backend operation does not exist yet (master plan §6.9):
   * rendered disabled with a visible "Not yet implemented" label.
   */
  notImplemented?: boolean;
}

export function Button({
  className,
  variant,
  size,
  loading = false,
  notImplemented = false,
  disabled,
  children,
  type = "button",
  ...props
}: ButtonProps) {
  return (
    <button
      type={type}
      className={cn(buttonVariants({ variant, size }), className)}
      disabled={disabled || loading || notImplemented}
      aria-busy={loading || undefined}
      title={notImplemented ? "Not yet implemented" : props.title}
      {...props}
    >
      {loading && <Spinner />}
      {children}
      {notImplemented && (
        <span className="rounded border border-current px-1 text-[10px] uppercase">
          Not yet implemented
        </span>
      )}
    </button>
  );
}
