import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { WordEditor } from "@/features/words/word-editor";

export const metadata: Metadata = { title: "New word" };

export default function NewWordPage() {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">New word</h1>
      <p className="mt-1 text-sm text-ink-600">
        Saved as a draft. Nothing reaches learners until it is published.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState />}>
          <WordEditor />
        </Suspense>
      </div>
    </div>
  );
}
