import { ApiErrorView } from "@/components/ui/api-error-view";
import { listCategories, listLearningPaths, listLessons } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";

import { PathEditor } from "./path-editor";

export async function LearningPathsView() {
  const [paths, lessons, categories] = await Promise.all([
    settle(listLearningPaths()),
    settle(listLessons()),
    settle(listCategories()),
  ]);
  if (!paths.ok) return <ApiErrorView error={paths.error} title="Could not load learning paths" />;
  if (!lessons.ok) return <ApiErrorView error={lessons.error} title="Could not load lessons" />;
  if (!categories.ok)
    return <ApiErrorView error={categories.error} title="Could not load categories" />;
  return (
    <PathEditor
      // A newer revision (after a save or "Load latest version") starts from the stored state.
      key={paths.data.map((path) => `${path.id}@${path.revision}`).join()}
      initialPaths={paths.data}
      lessons={[...lessons.data].sort((a, b) => a.title.localeCompare(b.title))}
      categories={[...categories.data].sort((a, b) => a.sortOrder - b.sortOrder)}
    />
  );
}
