import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { DraftCheck, VersionHistory } from "@/features/publishing/publishing-overview";

export const metadata: Metadata = { title: "Publishing" };

export default function PublishingPage() {
  return (
    <div className="flex max-w-5xl flex-col gap-10">
      <div>
        <h1 className="text-2xl font-semibold tracking-tight">Publishing</h1>
        <p className="mt-1 text-sm text-ink-600">
          Edits stay in the draft until it is published. Publishing gives learners the whole draft
          as one new version.
        </p>
      </div>
      <section aria-labelledby="draft-check">
        <h2 id="draft-check" className="mb-4 text-base font-semibold">
          Draft check
        </h2>
        <Suspense fallback={<LoadingState label="Checking the draft…" />}>
          <DraftCheck />
        </Suspense>
      </section>
      <section aria-labelledby="version-history">
        <h2 id="version-history" className="mb-4 text-base font-semibold">
          Version history
        </h2>
        <Suspense fallback={<LoadingState label="Loading versions…" />}>
          <VersionHistory />
        </Suspense>
      </section>
    </div>
  );
}
