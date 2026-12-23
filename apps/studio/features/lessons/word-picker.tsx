"use client";

import { useId, useState } from "react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { Word } from "@/lib/api/types";

import { englishOf } from "./lesson-schema";

const MAX_RESULTS = 12;

/** Finds words to add to a lesson (English, written form or legacy key). */
export function WordPicker({
  words,
  selectedIds,
  categoryId,
  onAdd,
}: {
  words: Word[];
  selectedIds: string[];
  categoryId: string;
  onAdd: (id: string) => void;
}) {
  const [query, setQuery] = useState("");
  const [sameCategory, setSameCategory] = useState(true);
  const searchId = useId();
  const needle = query.trim().toLowerCase();
  const selected = new Set(selectedIds);
  const candidates = words
    .filter((w) => !selected.has(w.id) && w.status !== "archived")
    .filter((w) => !(sameCategory && categoryId) || w.categoryIds.includes(categoryId))
    .filter(
      (w) =>
        !needle ||
        englishOf(w).toLowerCase().includes(needle) ||
        w.writtenForms.some((f) => f.value.toLowerCase().includes(needle)) ||
        (w.legacyKey ?? "").toLowerCase().includes(needle),
    )
    .sort((a, b) => englishOf(a).localeCompare(englishOf(b)));
  const shown = candidates.slice(0, MAX_RESULTS);

  return (
    <div className="flex flex-col gap-3 rounded-lg border border-dashed border-ink-300 p-4">
      <div className="flex flex-wrap items-end gap-3">
        <div className="flex min-w-56 flex-1 flex-col gap-1.5">
          <label htmlFor={searchId} className="text-sm font-medium text-ink-900">
            Find words to add
          </label>
          <Input
            id={searchId}
            type="search"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="English, written form or legacy key"
          />
        </div>
        {categoryId && (
          <label className="flex h-10 items-center gap-2 text-sm">
            <input
              type="checkbox"
              className="size-4 accent-ink-900"
              checked={sameCategory}
              onChange={(event) => setSameCategory(event.target.checked)}
            />
            Only words in this lesson&apos;s category
          </label>
        )}
      </div>
      <p className="text-xs text-ink-600" aria-live="polite">
        {candidates.length === 0
          ? "No matching words."
          : `${candidates.length} matching word(s)${candidates.length > MAX_RESULTS ? `, showing ${MAX_RESULTS}` : ""}.`}
      </p>
      {shown.length > 0 && (
        <ul className="flex flex-wrap gap-2" aria-label="Matching words">
          {shown.map((word) => (
            <li key={word.id}>
              <Button size="sm" variant="secondary" onClick={() => onAdd(word.id)}>
                Add {englishOf(word)}
              </Button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
