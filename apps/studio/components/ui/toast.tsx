"use client";

import { Toast as RadixToast } from "radix-ui";
import { createContext, use, useCallback, useState, type ReactNode } from "react";

import { cn } from "@/lib/utils/cn";

type ToastTone = "success" | "danger" | "info";

interface ToastMessage {
  id: number;
  title: string;
  description?: string;
  tone: ToastTone;
}

type Notify = (toast: { title: string; description?: string; tone?: ToastTone }) => void;

const ToastContext = createContext<Notify | null>(null);

const toneClasses: Record<ToastTone, string> = {
  success: "border-success-200",
  danger: "border-danger-200",
  info: "border-ink-200",
};

/** Polite, non-blocking notifications (Radix Toast: F8 focuses the viewport, swipe/Esc dismiss). */
export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<ToastMessage[]>([]);

  const notify = useCallback<Notify>(({ title, description, tone = "info" }) => {
    setToasts((current) => [
      ...current,
      { id: Date.now() + Math.random(), title, description, tone },
    ]);
  }, []);

  return (
    <ToastContext value={notify}>
      <RadixToast.Provider swipeDirection="right" duration={6000}>
        {children}
        {toasts.map((toast) => (
          <RadixToast.Root
            key={toast.id}
            type={toast.tone === "danger" ? "foreground" : "background"}
            onOpenChange={(open) => {
              if (!open) setToasts((current) => current.filter((item) => item.id !== toast.id));
            }}
            className={cn("rounded-md border bg-white p-4 shadow-lg", toneClasses[toast.tone])}
          >
            <RadixToast.Title className="text-sm font-medium text-ink-900">
              {toast.title}
            </RadixToast.Title>
            {toast.description && (
              <RadixToast.Description className="mt-1 text-sm text-ink-600">
                {toast.description}
              </RadixToast.Description>
            )}
            <RadixToast.Close className="mt-2 text-xs font-medium text-ink-700 underline">
              Dismiss
            </RadixToast.Close>
          </RadixToast.Root>
        ))}
        <RadixToast.Viewport className="fixed right-4 bottom-4 z-50 flex w-80 flex-col gap-2 outline-none" />
      </RadixToast.Provider>
    </ToastContext>
  );
}

export function useToast(): Notify {
  const notify = use(ToastContext);
  if (!notify) throw new Error("useToast must be used inside <ToastProvider>");
  return notify;
}
