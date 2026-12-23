import Link from "next/link";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { Badge } from "@/components/ui/badge";
import { buttonVariants } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { FormField } from "@/components/ui/form-field";
import { Select } from "@/components/ui/input";
import { EmptyState } from "@/components/ui/states";
import { StatusBadge } from "@/components/ui/status-badge";
import { listCategories, listLessons } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";
import type { Lesson } from "@/lib/api/types";

const questionsOf = (lesson: Lesson) =>
  lesson.exerciseSequence.reduce((sum, step) => sum + step.questionCount, 0);

export async function LessonsTable({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const params = await searchParams;
  const categoryId = typeof params.categoryId === "string" ? params.categoryId : "";
  const [lessons, categories] = await Promise.all([
    settle(listLessons()),
    settle(listCategories()),
  ]);
  if (!lessons.ok) return <ApiErrorView error={lessons.error} title="Could not load lessons" />;
  const categoryList = categories.ok
    ? [...categories.data].sort((a, b) => a.sortOrder - b.sortOrder)
    : [];
  const categoryTitle = new Map(categoryList.map((c) => [c.id, c.title]));
  const order = new Map(categoryList.map((c, i) => [c.id, i]));
  // The list endpoint has no filters or paging in contract v0.1; filter and sort here.
  const rows = lessons.data
    .filter((lesson) => !categoryId || lesson.categoryId === categoryId)
    .sort(
      (a, b) =>
        (order.get(a.categoryId ?? "") ?? 999) - (order.get(b.categoryId ?? "") ?? 999) ||
        a.title.localeCompare(b.title),
    );

  return (
    <div className="flex flex-col gap-4">
      <form
        method="get"
        action="/lessons"
        role="search"
        aria-label="Filter lessons"
        className="flex flex-wrap items-end gap-3"
      >
        <FormField label="Category">
          <Select name="categoryId" defaultValue={categoryId}>
            <option value="">All categories</option>
            {categoryList.map((category) => (
              <option key={category.id} value={category.id}>
                {category.title}
              </option>
            ))}
          </Select>
        </FormField>
        <button type="submit" className={buttonVariants({ variant: "secondary" })}>
          Apply filter
        </button>
        {categoryId && (
          <Link href="/lessons" className="h-10 content-center text-sm text-ink-700 underline">
            Clear filter
          </Link>
        )}
      </form>
      <DataTable
        caption="Lessons"
        rows={rows}
        rowKey={(lesson) => lesson.id}
        empty={
          <EmptyState
            title={categoryId ? "No lessons in this category" : "No lessons yet"}
            description="Create a lesson, add words and build its exercise sequence."
          />
        }
        columns={[
          {
            key: "title",
            header: "Lesson",
            cell: (lesson) => (
              <Link
                href={`/lessons/${lesson.id}`}
                className="font-medium text-ink-900 underline-offset-2 hover:underline"
              >
                {lesson.title}
              </Link>
            ),
          },
          {
            key: "category",
            header: "Category",
            cell: (lesson) =>
              lesson.categoryId ? (categoryTitle.get(lesson.categoryId) ?? "Unknown") : "—",
          },
          { key: "words", header: "Words", cell: (lesson) => lesson.wordIds.length },
          {
            key: "exercises",
            header: "Exercises",
            cell: (lesson) =>
              lesson.exerciseSequence.length === 0 ? (
                <Badge tone="warning">None yet</Badge>
              ) : (
                `${lesson.exerciseSequence.length} · ${questionsOf(lesson)} questions`
              ),
          },
          {
            key: "access",
            header: "Access",
            cell: (lesson) => (lesson.entitlement === "plus" ? "Plus" : "Free"),
          },
          {
            key: "status",
            header: "Status",
            cell: (lesson) => <StatusBadge status={lesson.status} />,
          },
        ]}
      />
    </div>
  );
}
