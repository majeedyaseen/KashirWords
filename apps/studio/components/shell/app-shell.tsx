import { Suspense, type ReactNode } from "react";

import { NAV_ITEMS } from "@/features/navigation/nav-items";

import { ApiConfigStatus } from "./api-config-status";
import { SideNav } from "./side-nav";

export function AppShell({ children }: { children: ReactNode }) {
  return (
    <div className="flex min-h-screen bg-paper text-ink-900">
      <a
        href="#main"
        className="sr-only z-50 rounded bg-white px-3 py-2 text-sm focus:not-sr-only focus:fixed focus:top-2 focus:left-2"
      >
        Skip to content
      </a>
      <aside className="flex w-72 shrink-0 flex-col gap-6 bg-ink-950 px-3 py-5">
        <div className="px-3">
          <p className="text-xs font-semibold tracking-[0.18em] text-chinar-400 uppercase">
            Kashir Words
          </p>
          <p className="text-lg font-semibold text-white">Studio</p>
        </div>
        <SideNav items={NAV_ITEMS} />
        <div className="mt-auto px-3">
          <Suspense fallback={<p className="text-xs text-ink-500">Checking configuration…</p>}>
            <ApiConfigStatus />
          </Suspense>
        </div>
      </aside>
      <main id="main" className="min-w-0 flex-1 px-10 py-8">
        {children}
      </main>
    </div>
  );
}
