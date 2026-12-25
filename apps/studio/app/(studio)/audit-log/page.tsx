import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { AuditLogTable } from "@/features/audit/audit-log-table";

export const metadata: Metadata = { title: "Audit log" };

export default function AuditLogPage({ searchParams }: PageProps<"/audit-log">) {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">Audit log</h1>
      <p className="mt-1 text-sm text-ink-600">
        Who changed what, newest first. Entries cannot be edited or removed.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading entries…" />}>
          <AuditLogTable searchParams={searchParams} />
        </Suspense>
      </div>
    </div>
  );
}
