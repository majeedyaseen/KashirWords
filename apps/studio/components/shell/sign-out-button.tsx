"use client";

import { useFormStatus } from "react-dom";

import { Spinner } from "@/components/ui/spinner";

export function SignOutButton() {
  const { pending } = useFormStatus();
  return (
    <button
      type="submit"
      disabled={pending}
      aria-busy={pending || undefined}
      className="-ml-2 inline-flex items-center gap-2 self-start rounded-md px-2 py-1 text-sm text-ink-200 hover:bg-ink-800 hover:text-white focus-visible:outline-2 focus-visible:outline-chinar-400 disabled:opacity-60"
    >
      {pending && <Spinner />}
      Sign out
    </button>
  );
}
