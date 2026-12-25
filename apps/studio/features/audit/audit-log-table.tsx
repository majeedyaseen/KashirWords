import Link from "next/link";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { buttonVariants } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { FormField } from "@/components/ui/form-field";
import { Select } from "@/components/ui/input";
import { EmptyState, ForbiddenState } from "@/components/ui/states";
import { ENTITY_LABELS, describeField, entityHref } from "@/features/publishing/issues";
import { listAuditLog } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";
import type { AuditEntry } from "@/lib/api/types";
import { getCurrentUser } from "@/lib/auth/dal";
import { canReadAuditLog } from "@/lib/auth/permissions";
import { formatUtc } from "@/lib/utils/date";

import { actionLabel, auditHref, auditQueryFrom } from "./audit-query";

function Changes({ entry }: { entry: AuditEntry }) {
  const fields = [
    ...new Set([...Object.keys(entry.before ?? {}), ...Object.keys(entry.after ?? {})]),
  ].sort();
  if (fields.length === 0) return <span className="text-xs text-ink-600">No details</span>;
  const show = (value: unknown) => (value === undefined ? "—" : JSON.stringify(value, null, 1));
  const values = (side: AuditEntry["before"]) => (side ?? {}) as Record<string, unknown>;
  return (
    <details>
      <summary className="cursor-pointer text-ink-700">
        {fields.length} {fields.length === 1 ? "field" : "fields"}
      </summary>
      <dl className="mt-2 flex max-w-xl flex-col gap-2 text-xs">
        {fields.map((field) => (
          <div key={field}>
            <dt className="font-medium text-ink-900">{describeField(field)}</dt>
            {entry.before && (
              <dd className="break-words text-ink-600">
                Before: <code className="font-mono">{show(values(entry.before)[field])}</code>
              </dd>
            )}
            <dd className="break-words text-ink-900">
              {entry.before && "After: "}
              <code className="font-mono">{show(values(entry.after)[field])}</code>
            </dd>
          </div>
        ))}
      </dl>
    </details>
  );
}

const actorLabel = ({ type, email, userId }: AuditEntry["actor"]) =>
  type === "user" ? (email ?? `User ${userId?.slice(0, 8) ?? "removed"}`) : actionLabel(type);

export async function AuditLogTable({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const query = auditQueryFrom(await searchParams);
  if (!canReadAuditLog((await getCurrentUser()).roles)) return <ForbiddenState />;
  const log = await settle(listAuditLog(query));
  if (!log.ok) return <ApiErrorView error={log.error} title="Could not load the audit log" />;
  const { items, nextCursor } = log.data;
  const filtered = Boolean(query.entityType || query.entityId);

  return (
    <div className="flex flex-col gap-4">
      <form
        method="get"
        action="/audit-log"
        role="search"
        aria-label="Filter audit log"
        className="flex flex-wrap items-end gap-3"
      >
        <FormField label="Kind of item">
          <Select name="entityType" defaultValue={query.entityType ?? ""}>
            <option value="">All kinds</option>
            {Object.entries(ENTITY_LABELS).map(([type, label]) => (
              <option key={type} value={type}>
                {label}
              </option>
            ))}
          </Select>
        </FormField>
        <button type="submit" className={buttonVariants({ variant: "secondary" })}>
          Apply filter
        </button>
        {filtered && (
          <Link href="/audit-log" className="h-10 content-center text-sm text-ink-700 underline">
            Clear filter
          </Link>
        )}
      </form>
      {query.entityId && (
        <p className="text-sm text-ink-600">
          Only entries for item <code className="font-mono">{query.entityId.slice(0, 8)}</code>.
        </p>
      )}
      <DataTable
        caption="Audit log"
        rows={items}
        rowKey={(entry) => entry.id}
        empty={<EmptyState title={filtered ? "No entries match this filter" : "No entries yet"} />}
        columns={[
          {
            key: "when",
            header: "When (UTC)",
            className: "whitespace-nowrap align-top",
            cell: (entry) => formatUtc(entry.occurredAt),
          },
          {
            key: "who",
            header: "Who",
            className: "align-top",
            cell: (entry) => actorLabel(entry.actor),
          },
          {
            key: "action",
            header: "What happened",
            className: "align-top",
            cell: (entry) => actionLabel(entry.action),
          },
          {
            key: "item",
            header: "Item",
            className: "align-top",
            cell: (entry) => {
              const href = entityHref(entry.entityType, entry.entityId);
              const id = entry.entityId?.slice(0, 8);
              return (
                <span className="flex flex-col gap-0.5">
                  {href ? (
                    <Link href={href} className="underline underline-offset-2">
                      {ENTITY_LABELS[entry.entityType]} {id}
                    </Link>
                  ) : (
                    `${ENTITY_LABELS[entry.entityType]} ${id ?? ""}`
                  )}
                  {entry.entityId && !query.entityId && (
                    <Link
                      href={auditHref({ entityId: entry.entityId })}
                      aria-label={`History of ${ENTITY_LABELS[entry.entityType]} ${id}`}
                      className="text-xs text-ink-700 underline"
                    >
                      History
                    </Link>
                  )}
                </span>
              );
            },
          },
          {
            key: "changes",
            header: "Changes",
            className: "align-top",
            cell: (entry) => <Changes entry={entry} />,
          },
        ]}
      />
      <nav aria-label="Pagination" className="flex items-center justify-between text-sm">
        {query.cursor ? (
          <Link href={auditHref({ ...query, cursor: undefined })} className="underline">
            ← First page
          </Link>
        ) : (
          <span />
        )}
        {nextCursor && (
          <Link href={auditHref({ ...query, cursor: nextCursor })} className="underline">
            Next page →
          </Link>
        )}
      </nav>
    </div>
  );
}
