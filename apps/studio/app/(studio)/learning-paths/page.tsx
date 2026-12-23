import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { LearningPathsView } from "@/features/learning-paths/learning-paths-view";

export const metadata: Metadata = { title: "Learning paths" };

export default function LearningPathsPage() {
  return (
    <div className="max-w-5xl">
      <h1 className="text-2xl font-semibold tracking-tight">Learning paths</h1>
      <p className="mt-1 text-sm text-ink-600">
        The journey learners follow: units in order, each with a category, a map location and its
        lessons. Changes are drafts until the next content version is published.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading learning paths…" />}>
          <LearningPathsView />
        </Suspense>
      </div>
    </div>
  );
}
