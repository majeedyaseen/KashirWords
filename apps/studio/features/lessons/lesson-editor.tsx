import { notFound } from "next/navigation";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { StatusBadge } from "@/components/ui/status-badge";
import {
  getActiveRewardConfiguration,
  getLesson,
  listAllWords,
  listCategories,
} from "@/lib/api/admin";
import { ApiError } from "@/lib/api/errors";
import { settle } from "@/lib/api/settle";

import { LessonForm } from "./lesson-form";

export async function LessonEditor({
  params,
  searchParams,
}: {
  params?: Promise<{ id: string }>;
  searchParams?: Promise<Record<string, string | string[] | undefined>>;
}) {
  const id = params ? (await params).id : undefined;
  const requestedCategory = searchParams ? (await searchParams).categoryId : undefined;
  const [found, words, categories, rewards] = await Promise.all([
    id ? settle(getLesson(id)) : Promise.resolve(undefined),
    settle(listAllWords()),
    settle(listCategories()),
    settle(getActiveRewardConfiguration()),
  ]);
  if (found && !found.ok) {
    if (found.error instanceof ApiError && found.error.status === 404) notFound();
    return <ApiErrorView error={found.error} title="Could not load this lesson" />;
  }
  if (!words.ok) return <ApiErrorView error={words.error} title="Could not load words" />;
  if (!categories.ok)
    return <ApiErrorView error={categories.error} title="Could not load categories" />;
  const lesson = found?.data;
  const sorted = [...categories.data].sort((a, b) => a.sortOrder - b.sortOrder);
  const defaultCategoryId =
    typeof requestedCategory === "string" && sorted.some((c) => c.id === requestedCategory)
      ? requestedCategory
      : undefined;

  return (
    <div className="flex flex-col gap-6">
      {lesson && (
        <p className="flex flex-wrap items-center gap-2 text-sm text-ink-600">
          <StatusBadge status={lesson.status} />
          <span>Revision {lesson.revision}</span>
          {lesson.legacyKey && (
            <span>
              · Legacy key <code className="font-mono">{lesson.legacyKey}</code>
            </span>
          )}
        </p>
      )}
      <LessonForm
        lesson={lesson}
        categories={sorted}
        words={words.data}
        rewards={rewards.ok ? rewards.data : null}
        defaultCategoryId={defaultCategoryId}
      />
    </div>
  );
}
