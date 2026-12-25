import Link from "next/link";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { DataTable } from "@/components/ui/data-table";
import { EmptyState } from "@/components/ui/states";
import { getDashboard } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";

function Stat({ label, value, hint }: { label: string; value: string; hint?: string }) {
  return (
    <div className="rounded-lg border border-ink-200 bg-white px-5 py-4">
      <dt className="text-xs font-medium tracking-wide text-ink-600 uppercase">{label}</dt>
      <dd className="mt-1 text-2xl font-semibold text-ink-900 tabular-nums">{value}</dd>
      {hint && <dd className="mt-0.5 text-xs text-ink-600">{hint}</dd>}
    </div>
  );
}

const dateFormat = new Intl.DateTimeFormat("en-GB", {
  dateStyle: "medium",
  timeStyle: "short",
  timeZone: "UTC",
});

/** Figures come only from GET /admin/dashboard; nothing is computed or estimated here. */
export async function DashboardSummary() {
  const result = await settle(getDashboard());
  if (!result.ok)
    return <ApiErrorView error={result.error} title="Could not load dashboard figures" />;
  const summary = result.data;
  const count = (value: number | undefined) =>
    value === undefined ? "—" : value.toLocaleString("en-GB");

  return (
    <div className="flex flex-col gap-8">
      <dl className="grid grid-cols-2 gap-4 lg:grid-cols-3">
        <Stat label="Words" value={count(summary.wordCount)} />
        <Stat label="Categories" value={count(summary.categoryCount)} />
        <Stat label="Lessons" value={count(summary.lessonCount)} />
        <Stat
          label="Draft changes"
          value={count(summary.draftChangeCount)}
          hint="Not yet published"
        />
        <Stat
          label="Published version"
          value={summary.activeVersion ? `v${summary.activeVersion}` : "None"}
          hint={summary.activeVersion ? undefined : "Nothing published from Studio yet"}
        />
        <Stat label="Assets awaiting processing" value={count(summary.assetsPendingCount)} />
      </dl>

      <Link href="/publishing" className="self-start text-sm text-ink-700 underline">
        Check and publish the draft
      </Link>

      <section aria-labelledby="recent-publications">
        <h2 id="recent-publications" className="text-base font-semibold">
          Recent publishing activity
        </h2>
        {summary.recentPublications?.length ? (
          <DataTable
            className="mt-3"
            caption="Recent publications"
            rows={summary.recentPublications}
            rowKey={(row) => String(row.version)}
            columns={[
              { key: "version", header: "Version", cell: (row) => `v${row.version}` },
              {
                key: "when",
                header: "Published (UTC)",
                cell: (row) => dateFormat.format(new Date(row.publishedAt)),
              },
              { key: "notes", header: "Notes", cell: (row) => row.notes },
            ]}
          />
        ) : (
          <EmptyState
            className="mt-3"
            title="No publications yet"
            description="Published content versions are listed here."
          />
        )}
      </section>
    </div>
  );
}
