import { cva, type VariantProps } from "class-variance-authority";
import type { ReactNode } from "react";

import { cn } from "@/lib/utils/cn";

const alertVariants = cva("rounded-md border px-4 py-3 text-sm", {
  variants: {
    tone: {
      info: "border-ink-200 bg-white text-ink-800",
      success: "border-success-200 bg-success-50 text-success-800",
      warning: "border-warning-200 bg-warning-50 text-warning-800",
      danger: "border-danger-200 bg-danger-50 text-danger-800",
    },
  },
  defaultVariants: { tone: "info" },
});

/** Inline message. `danger` alerts are announced immediately (role="alert"). */
export function Alert({
  tone,
  title,
  children,
  className,
}: VariantProps<typeof alertVariants> & {
  title?: ReactNode;
  children?: ReactNode;
  className?: string;
}) {
  return (
    <div
      role={tone === "danger" ? "alert" : "status"}
      className={cn(alertVariants({ tone }), className)}
    >
      {title && <p className="font-medium">{title}</p>}
      {children && <div className={title ? "mt-1" : undefined}>{children}</div>}
    </div>
  );
}
