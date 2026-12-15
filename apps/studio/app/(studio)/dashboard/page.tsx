import type { Metadata } from "next";

import { EmptyState } from "@/components/ui/states";

export const metadata: Metadata = { title: "Dashboard" };

export default function DashboardPage() {
  return (
    <div className="max-w-3xl">
      <h1 className="text-2xl font-semibold tracking-tight">Dashboard</h1>
      <p className="mt-1 text-sm text-ink-600">Operational overview of Kashir Words content.</p>

      <EmptyState
        className="mt-8"
        title="No metrics yet"
        description="Word, category and lesson counts, drafts, the published content version and recent publishing activity will appear here once the dashboard is connected to the API (milestone S2). No figures are shown until they come from the backend."
      />
    </div>
  );
}
