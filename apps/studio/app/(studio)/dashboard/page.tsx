import type { Metadata } from "next";

export const metadata: Metadata = { title: "Dashboard" };

export default function DashboardPage() {
  return (
    <div className="max-w-3xl">
      <h1 className="text-2xl font-semibold tracking-tight">Dashboard</h1>
      <p className="mt-1 text-sm text-ink-600">Operational overview of Kashir Words content.</p>

      <section
        aria-labelledby="dashboard-empty-title"
        className="mt-8 rounded-lg border border-dashed border-ink-300 bg-white px-6 py-10 text-center"
      >
        <h2 id="dashboard-empty-title" className="text-base font-medium">
          No metrics yet
        </h2>
        <p className="mx-auto mt-2 max-w-md text-sm text-ink-600">
          The Studio is not connected to the Kashir Words API yet. Word, category and lesson counts,
          drafts, the published content version and recent publishing activity will appear here once
          sign-in (S1) and the dashboard endpoint (S2) are in place. No figures are shown until they
          come from the backend.
        </p>
      </section>
    </div>
  );
}
