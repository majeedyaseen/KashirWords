import Link from "next/link";

import { Alert } from "@/components/ui/alert";
import type { ValidationIssue, ValidationReport } from "@/lib/api/types";

import { ENTITY_LABELS, describeField, entityHref, groupIssues } from "./issues";

function IssueList({
  title,
  hint,
  issues,
  names,
}: {
  title: string;
  hint: string;
  issues: ValidationIssue[];
  names: Record<string, string>;
}) {
  if (issues.length === 0) return null;
  return (
    <section aria-label={title}>
      <h3 className="text-sm font-semibold text-ink-900">
        {title} ({issues.length})
      </h3>
      <p className="mt-1 text-sm text-ink-600">{hint}</p>
      <ul className="mt-3 flex flex-col divide-y divide-ink-100 rounded-lg border border-ink-200 bg-white">
        {groupIssues(issues).map((group) => {
          const href = entityHref(group.entityType, group.entityId);
          const type = group.entityType ? ENTITY_LABELS[group.entityType] : "Whole draft";
          const name = group.entityId
            ? (names[group.entityId] ?? group.entityId.slice(0, 8))
            : undefined;
          return (
            <li key={group.key} className="grid gap-1 px-4 py-3 text-sm sm:grid-cols-[14rem_1fr]">
              <div>
                <span className="text-xs text-ink-600">{type}</span>
                {name && (
                  <p className="font-medium text-ink-900">
                    {href ? (
                      <Link href={href} className="underline underline-offset-2">
                        {name}
                      </Link>
                    ) : (
                      name
                    )}
                  </p>
                )}
              </div>
              <ul className="flex flex-col gap-1">
                {group.issues.map((issue, index) => (
                  <li key={index} className="text-ink-900">
                    {issue.message}
                    {issue.field && (
                      <span className="ml-2 text-xs text-ink-600">
                        {describeField(issue.field)}
                      </span>
                    )}
                  </li>
                ))}
              </ul>
            </li>
          );
        })}
      </ul>
    </section>
  );
}

export function ValidationResults({
  report,
  names,
}: {
  report: ValidationReport;
  /** Titles of the items in the report, by id. */
  names: Record<string, string>;
}) {
  const errors = report.issues.filter((issue) => issue.severity === "error");
  const warnings = report.issues.filter((issue) => issue.severity === "warning");
  return (
    <div className="flex flex-col gap-6">
      {report.valid ? (
        <Alert tone="success" title="The draft can be published">
          {warnings.length === 0
            ? "No problems found."
            : "The warnings below do not block publishing."}
        </Alert>
      ) : (
        <Alert tone="warning" title="The draft cannot be published yet">
          Fix the errors below, then check again. Learners keep the current version meanwhile.
        </Alert>
      )}
      <IssueList
        title="Errors"
        hint="Learners could reach these from a learning path, so they block publishing."
        issues={errors}
        names={names}
      />
      <IssueList
        title="Warnings"
        hint="Unfinished items outside the learning paths are left out and stay drafts."
        issues={warnings}
        names={names}
      />
    </div>
  );
}
