import type { ContentStatus } from "@/lib/api/types";

import { Badge } from "./badge";

const TONES = { draft: "warning", published: "success", archived: "neutral" } as const;
const LABELS: Record<ContentStatus, string> = {
  draft: "Draft",
  published: "Published",
  archived: "Archived",
};

export function StatusBadge({ status }: { status: ContentStatus }) {
  return <Badge tone={TONES[status]}>{LABELS[status]}</Badge>;
}
