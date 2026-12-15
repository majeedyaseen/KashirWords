import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { DashboardSummary } from "@/features/dashboard/dashboard-summary";

export const metadata: Metadata = { title: "Dashboard" };

export default function DashboardPage() {
  return (
    <div className="max-w-5xl">
      <h1 className="text-2xl font-semibold tracking-tight">Dashboard</h1>
      <p className="mt-1 text-sm text-ink-600">Operational overview of Kashir Words content.</p>
      <div className="mt-8">
        <Suspense fallback={<LoadingState label="Loading figures…" />}>
          <DashboardSummary />
        </Suspense>
      </div>
    </div>
  );
}
