import { Suspense } from "react";

import { AppShell } from "@/components/shell/app-shell";
import { LoadingState } from "@/components/ui/states";
import { ToastProvider } from "@/components/ui/toast";
import { requireSession } from "@/lib/auth/dal";

async function RequireSession({ children }: { children: React.ReactNode }) {
  await requireSession();
  return children;
}

export default function StudioLayout({ children }: LayoutProps<"/">) {
  return (
    <ToastProvider>
      <AppShell>
        <Suspense fallback={<LoadingState />}>
          <RequireSession>{children}</RequireSession>
        </Suspense>
      </AppShell>
    </ToastProvider>
  );
}
