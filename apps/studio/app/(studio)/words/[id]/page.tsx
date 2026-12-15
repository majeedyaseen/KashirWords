import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { WordEditor } from "@/features/words/word-editor";

export const metadata: Metadata = { title: "Edit word" };

export default function EditWordPage({ params }: PageProps<"/words/[id]">) {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">Edit word</h1>
      <div className="mt-4">
        <Suspense fallback={<LoadingState />}>
          <WordEditor params={params} />
        </Suspense>
      </div>
    </div>
  );
}
