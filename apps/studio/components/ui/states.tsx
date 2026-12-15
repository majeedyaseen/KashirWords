import type { ReactNode } from "react";

import { cn } from "@/lib/utils/cn";

import { Spinner } from "./spinner";

function Frame({
  className,
  children,
  ...rest
}: {
  className?: string;
  children: ReactNode;
  role?: string;
  "aria-live"?: "polite";
}) {
  return (
    <div
      className={cn(
        "flex flex-col items-center rounded-lg border border-dashed border-ink-300 bg-white px-6 py-10 text-center",
        className,
      )}
      {...rest}
    >
      {children}
    </div>
  );
}

export function EmptyState({
  title,
  description,
  action,
  className,
}: {
  title: ReactNode;
  description?: ReactNode;
  action?: ReactNode;
  className?: string;
}) {
  return (
    <Frame className={className}>
      <h2 className="text-base font-medium text-ink-900">{title}</h2>
      {description && <div className="mt-2 max-w-md text-sm text-ink-600">{description}</div>}
      {action && <div className="mt-4">{action}</div>}
    </Frame>
  );
}

export function LoadingState({
  label = "Loading…",
  className,
}: {
  label?: string;
  className?: string;
}) {
  return (
    <div
      role="status"
      aria-live="polite"
      className={cn("flex items-center gap-2 py-6 text-sm text-ink-600", className)}
    >
      <Spinner />
      <span>{label}</span>
    </div>
  );
}

export function ErrorState({
  title = "Something went wrong",
  description,
  action,
  className,
}: {
  title?: ReactNode;
  description?: ReactNode;
  action?: ReactNode;
  className?: string;
}) {
  return (
    <Frame role="alert" className={cn("border-danger-200", className)}>
      <h2 className="text-base font-medium text-danger-800">{title}</h2>
      {description && <div className="mt-2 max-w-md text-sm text-ink-700">{description}</div>}
      {action && <div className="mt-4">{action}</div>}
    </Frame>
  );
}

export function ForbiddenState({ className }: { className?: string }) {
  return (
    <ErrorState
      className={className}
      title="You don't have access to this"
      description="Your role does not include this section. Ask a Super Admin if you need access."
    />
  );
}
