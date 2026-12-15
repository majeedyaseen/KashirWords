import { notFound } from "next/navigation";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { StatusBadge } from "@/components/ui/status-badge";
import { getWord, listCategories } from "@/lib/api/admin";
import { ApiError } from "@/lib/api/errors";
import { settle } from "@/lib/api/settle";
import { getCurrentUser } from "@/lib/auth/dal";
import { canVerifyWrittenForms } from "@/lib/auth/permissions";

import { WordForm } from "./word-form";

const dateFormat = new Intl.DateTimeFormat("en-GB", {
  dateStyle: "medium",
  timeStyle: "short",
  timeZone: "UTC",
});

export async function WordEditor({ params }: { params?: Promise<{ id: string }> }) {
  const id = params ? (await params).id : undefined;
  const [user, word, categories] = await Promise.all([
    getCurrentUser(),
    id ? settle(getWord(id)) : Promise.resolve(undefined),
    settle(listCategories()),
  ]);
  if (word && !word.ok) {
    if (word.error instanceof ApiError && word.error.status === 404) notFound();
    return <ApiErrorView error={word.error} title="Could not load this word" />;
  }
  if (!categories.ok)
    return <ApiErrorView error={categories.error} title="Could not load categories" />;
  const sorted = [...categories.data].sort((a, b) => a.sortOrder - b.sortOrder);
  const current = word?.data;

  return (
    <div className="flex flex-col gap-6">
      {current && (
        <p className="flex flex-wrap items-center gap-2 text-sm text-ink-600">
          <StatusBadge status={current.status} />
          <span>Revision {current.revision}</span>
          {current.updatedAt && (
            <span>· Updated {dateFormat.format(new Date(current.updatedAt))} UTC</span>
          )}
          {current.legacyKey && (
            <span>
              · Legacy key <code className="font-mono">{current.legacyKey}</code>
            </span>
          )}
        </p>
      )}
      <WordForm word={current} categories={sorted} canVerify={canVerifyWrittenForms(user.roles)} />
    </div>
  );
}
