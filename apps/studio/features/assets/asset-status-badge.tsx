import { Badge } from "@/components/ui/badge";
import type { AssetStatus } from "@/lib/api/types";

const TONES = {
  pendingUpload: "warning",
  processing: "warning",
  ready: "success",
  failed: "danger",
  archived: "neutral",
} as const;

export const ASSET_STATUS_LABELS: Record<AssetStatus, string> = {
  pendingUpload: "Awaiting upload",
  processing: "Processing",
  ready: "Ready",
  failed: "Failed checks",
  archived: "Archived",
};

export function AssetStatusBadge({ status }: { status: AssetStatus }) {
  return <Badge tone={TONES[status]}>{ASSET_STATUS_LABELS[status]}</Badge>;
}
