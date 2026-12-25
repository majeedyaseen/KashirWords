import Link from "next/link";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { Badge } from "@/components/ui/badge";
import { buttonVariants } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { FormField } from "@/components/ui/form-field";
import { Input, Select } from "@/components/ui/input";
import { ScriptText } from "@/components/ui/script-text";
import { EmptyState } from "@/components/ui/states";
import { StatusBadge } from "@/components/ui/status-badge";
import { VerificationBadge } from "@/components/ui/verification-badge";
import { listCategories, listWords } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";
import type { Word } from "@/lib/api/types";

import { wordQueryFrom, wordsHref } from "./words-query";

const englishOf = (word: Word) =>
  word.translations.find((t) => t.language === "en")?.value ??
  word.translations[0]?.value ??
  "(no translation)";

export async function WordsTable({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const query = wordQueryFrom(await searchParams);
  const [words, categories] = await Promise.all([
    settle(listWords(query)),
    settle(listCategories()),
  ]);
  if (!words.ok) return <ApiErrorView error={words.error} title="Could not load words" />;
  const categoryList = categories.ok
    ? [...categories.data].sort((a, b) => a.sortOrder - b.sortOrder)
    : [];
  const categoryTitle = new Map(categoryList.map((c) => [c.id, c.title]));
  const items = words.data.items ?? [];
  const filtered = Boolean(query.q || query.categoryId || query.status);

  return (
    <div className="flex flex-col gap-4">
      <form
        method="get"
        action="/words"
        role="search"
        aria-label="Filter words"
        className="flex flex-wrap items-end gap-3"
      >
        <FormField label="Search" className="min-w-56 flex-1">
          <Input
            type="search"
            name="q"
            defaultValue={query.q}
            placeholder="English, written form or legacy key"
          />
        </FormField>
        <FormField label="Category">
          <Select name="categoryId" defaultValue={query.categoryId ?? ""}>
            <option value="">All categories</option>
            {categoryList.map((category) => (
              <option key={category.id} value={category.id}>
                {category.title}
              </option>
            ))}
          </Select>
        </FormField>
        <FormField label="Status">
          <Select name="status" defaultValue={query.status ?? ""}>
            <option value="">Any status</option>
            <option value="draft">Draft</option>
            <option value="published">Published</option>
            <option value="archived">Archived</option>
          </Select>
        </FormField>
        <button type="submit" className={buttonVariants({ variant: "secondary" })}>
          Apply filters
        </button>
        {filtered && (
          <Link href="/words" className="pb-2.5 text-sm text-ink-700 underline">
            Clear
          </Link>
        )}
      </form>

      {items.length === 0 && !query.cursor ? (
        filtered ? (
          <EmptyState
            title="No words match these filters"
            description="Try a different search or clear the filters."
          />
        ) : (
          <EmptyState
            title="No words yet"
            description="Create the first word from a verified source."
            action={
              <Link href="/words/new" className={buttonVariants()}>
                New word
              </Link>
            }
          />
        )
      ) : (
        <DataTable
          caption="Words"
          rows={items}
          rowKey={(row) => row.id}
          empty="No more words on this page."
          columns={[
            {
              key: "english",
              header: "English",
              cell: (row) => (
                <Link
                  href={`/words/${row.id}`}
                  className="font-medium text-ink-900 underline-offset-2 hover:underline"
                >
                  {englishOf(row)}
                </Link>
              ),
            },
            {
              key: "forms",
              header: "Written forms",
              cell: (row) =>
                row.writtenForms.length === 0 ? (
                  <span className="text-ink-600">None</span>
                ) : (
                  <ul className="flex flex-col gap-1">
                    {row.writtenForms.map((form) => (
                      <li key={form.script} className="flex flex-wrap items-center gap-2">
                        <ScriptText script={form.script}>{form.value}</ScriptText>
                        <VerificationBadge status={form.verificationStatus} />
                      </li>
                    ))}
                  </ul>
                ),
            },
            {
              key: "categories",
              header: "Categories",
              cell: (row) =>
                row.categoryIds.map((id) => categoryTitle.get(id) ?? "Unknown").join(", ") || "—",
            },
            {
              key: "audio",
              header: "Audio",
              cell: (row) =>
                row.audioAssetId ? (
                  <Badge tone="success">Attached</Badge>
                ) : (
                  <Badge tone="warning">Missing</Badge>
                ),
            },
            { key: "status", header: "Status", cell: (row) => <StatusBadge status={row.status} /> },
          ]}
        />
      )}

      <nav aria-label="Pagination" className="flex items-center justify-between text-sm">
        {query.cursor ? (
          <Link href={wordsHref(query, { cursor: null })} className="underline">
            ← First page
          </Link>
        ) : (
          <span />
        )}
        {words.data.nextCursor && (
          <Link href={wordsHref(query, { cursor: words.data.nextCursor })} className="underline">
            Next page →
          </Link>
        )}
      </nav>
    </div>
  );
}
