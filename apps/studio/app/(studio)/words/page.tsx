import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";

import { buttonVariants } from "@/components/ui/button";
import { LoadingState } from "@/components/ui/states";
import { WordsTable } from "@/features/words/words-table";

export const metadata: Metadata = { title: "Words" };

export default function WordsPage({ searchParams }: PageProps<"/words">) {
  return (
    <div className="max-w-6xl">
      <div className="flex items-start justify-between gap-4">
        <div>
          <h1 className="text-2xl font-semibold tracking-tight">Words</h1>
          <p className="mt-1 text-sm text-ink-600">
            Kashmiri vocabulary. Written forms come only from verified sources; legacy spellings
            need review.
          </p>
        </div>
        <Link href="/words/new" className={buttonVariants()}>
          New word
        </Link>
      </div>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading words…" />}>
          <WordsTable searchParams={searchParams} />
        </Suspense>
      </div>
    </div>
  );
}
