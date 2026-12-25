import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { LessonEditor } from "@/features/lessons/lesson-editor";

export const metadata: Metadata = { title: "Edit lesson" };

export default function EditLessonPage({ params }: PageProps<"/lessons/[id]">) {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">Edit lesson</h1>
      <div className="mt-4">
        <Suspense fallback={<LoadingState />}>
          <LessonEditor params={params} />
        </Suspense>
      </div>
    </div>
  );
}
