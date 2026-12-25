import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";

import { buttonVariants } from "@/components/ui/button";
import { LoadingState } from "@/components/ui/states";
import { LessonsTable } from "@/features/lessons/lessons-table";

export const metadata: Metadata = { title: "Lessons" };

export default function LessonsPage({ searchParams }: PageProps<"/lessons">) {
  return (
    <div className="max-w-6xl">
      <div className="flex items-start justify-between gap-4">
        <div>
          <h1 className="text-2xl font-semibold tracking-tight">Lessons</h1>
          <p className="mt-1 text-sm text-ink-600">
            Words taught together and the exercises learners play. Arrange lessons into units on the
            Learning paths page.
          </p>
        </div>
        <Link href="/lessons/new" className={buttonVariants()}>
          New lesson
        </Link>
      </div>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading lessons…" />}>
          <LessonsTable searchParams={searchParams} />
        </Suspense>
      </div>
    </div>
  );
}
