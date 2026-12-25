import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { LessonEditor } from "@/features/lessons/lesson-editor";

export const metadata: Metadata = { title: "New lesson" };

export default function NewLessonPage({ searchParams }: PageProps<"/lessons/new">) {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">New lesson</h1>
      <p className="mt-1 text-sm text-ink-600">
        Saved as a draft. Nothing reaches learners until it is published.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState />}>
          <LessonEditor searchParams={searchParams} />
        </Suspense>
      </div>
    </div>
  );
}
