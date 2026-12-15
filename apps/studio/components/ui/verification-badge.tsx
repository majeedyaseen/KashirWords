import type { VerificationStatus } from "@/lib/api/types";

import { Badge } from "./badge";

const LABELS: Record<
  VerificationStatus,
  { label: string; tone: "success" | "warning" | "neutral" }
> = {
  verified: { label: "Verified", tone: "success" },
  legacy: { label: "Legacy — needs review", tone: "warning" },
  unverified: { label: "Unverified", tone: "neutral" },
};

export function VerificationBadge({ status }: { status: VerificationStatus }) {
  const { label, tone } = LABELS[status];
  return <Badge tone={tone}>{label}</Badge>;
}
