import { ApiErrorView } from "@/components/ui/api-error-view";
import { Badge } from "@/components/ui/badge";
import { DataTable } from "@/components/ui/data-table";
import { EmptyState } from "@/components/ui/states";
import { englishOf } from "@/features/lessons/lesson-schema";
import {
  listAllWords,
  listAuditLog,
  listCategories,
  listLearningPaths,
  listLessons,
  listPublications,
  validateContent,
} from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";
import type { Publication, ValidationReport } from "@/lib/api/types";
import { getCurrentUser } from "@/lib/auth/dal";
import { canPublish, canReadAuditLog } from "@/lib/auth/permissions";
import { formatUtc } from "@/lib/utils/date";

import { CheckAgainButton, PublishButton, RollbackButton } from "./publish-controls";
import { ValidationResults } from "./validation-results";

/** Titles of the items a report mentions. A list that cannot be loaded leaves short ids. */
async function namesFor(report: ValidationReport): Promise<Record<string, string>> {
  const types = new Set(report.issues.map((issue) => issue.entityType));
  const load = async <T extends { id: string }>(
    needed: boolean,
    list: () => Promise<T[]>,
    name: (item: T) => string,
  ) => {
    const result = needed ? await settle(list()) : undefined;
    return result?.ok ? result.data.map((item) => [item.id, name(item)] as const) : [];
  };
  const titled = (item: { title: string }) => item.title;
  const lists = await Promise.all([
    load(types.has("word"), listAllWords, englishOf),
    load(types.has("lesson"), () => listLessons(), titled),
    load(types.has("category"), listCategories, titled),
    load(types.has("learningPath"), listLearningPaths, titled),
  ]);
  return Object.fromEntries(lists.flat());
}

export async function DraftCheck() {
  const [user, report] = await Promise.all([getCurrentUser(), settle(validateContent())]);
  if (!report.ok) return <ApiErrorView error={report.error} title="Could not check the draft" />;
  const names = await namesFor(report.data);
  return (
    <div className="flex flex-col gap-6">
      <div className="flex flex-wrap items-center gap-3">
        {canPublish(user.roles) ? (
          <PublishButton
            draftRevision={report.data.draftRevision}
            valid={report.data.valid}
            warningCount={report.data.issues.filter((i) => i.severity === "warning").length}
          />
        ) : (
          <p className="text-sm text-ink-600">
            You can check the draft. A Reviewer / Publisher or Super Admin publishes it.
          </p>
        )}
        <CheckAgainButton />
      </div>
      <ValidationResults report={report.data} names={names} />
    </div>
  );
}

/** Publications carry only user ids; the audit log has the addresses, for roles that may read it. */
async function publisherEmails(): Promise<Map<string, string>> {
  const log = await settle(listAuditLog({ entityType: "publication", limit: 200 }));
  if (!log.ok) return new Map();
  return new Map(
    log.data.items.flatMap(({ actor }) =>
      actor.userId && actor.email ? [[actor.userId, actor.email] as const] : [],
    ),
  );
}

export async function VersionHistory() {
  const user = await getCurrentUser();
  const [publications, emails] = await Promise.all([
    settle(listPublications()),
    canReadAuditLog(user.roles) ? publisherEmails() : new Map<string, string>(),
  ]);
  if (!publications.ok)
    return <ApiErrorView error={publications.error} title="Could not load the version history" />;
  const publishedBy = ({ publishedBy: id }: Publication) =>
    id === null
      ? "System or removed user"
      : id === user.id
        ? "You"
        : (emails.get(id) ?? `User ${id.slice(0, 8)}`);

  return (
    <DataTable
      caption="Published versions"
      rows={publications.data}
      rowKey={(row) => String(row.version)}
      empty={
        <EmptyState
          title="Nothing published yet"
          description="The app uses its built-in content until the first version is published."
        />
      }
      columns={[
        {
          key: "version",
          header: "Version",
          cell: (row) => (
            <span className="flex items-center gap-2 font-medium">
              v{row.version}
              {row.isActive && <Badge tone="success">Live</Badge>}
            </span>
          ),
        },
        {
          key: "when",
          header: "Published (UTC)",
          className: "whitespace-nowrap",
          cell: (row) => formatUtc(row.publishedAt),
        },
        { key: "by", header: "By", cell: publishedBy },
        {
          key: "notes",
          header: "Notes",
          cell: (row) => (
            <span className="flex flex-col gap-0.5">
              <span className="break-words whitespace-pre-line">{row.notes}</span>
              {row.rolledBackFromVersion !== null && (
                <span className="text-xs text-ink-600">
                  Same content as v{row.rolledBackFromVersion}
                </span>
              )}
            </span>
          ),
        },
        ...(canPublish(user.roles)
          ? [
              {
                key: "actions",
                header: <span className="sr-only">Actions</span>,
                className: "text-right",
                cell: (row: Publication) =>
                  row.isActive ? null : <RollbackButton version={row.version} />,
              },
            ]
          : []),
      ]}
    />
  );
}
