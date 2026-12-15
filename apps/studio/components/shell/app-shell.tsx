import { Suspense, type ReactNode } from "react";

import { ApiConfigStatus } from "./api-config-status";
import { NavSkeleton, RoleAwareNav } from "./role-aware-nav";
import { UserMenu } from "./user-menu";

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
        <Suspense fallback={<NavSkeleton />}>
          <RoleAwareNav />
        </Suspense>
        <div className="mt-auto flex flex-col gap-4 px-3">
          <Suspense fallback={null}>
            <UserMenu />
          </Suspense>
          <Suspense fallback={<p className="text-xs text-ink-400">Checking configuration…</p>}>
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
