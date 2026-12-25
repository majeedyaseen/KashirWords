/** MOCK ONLY. Append-only audit trail of the in-memory store. */
import type { AuditEntityType, AuditEntry } from "@/lib/api/types";

import { mockStore } from "./mock-content-store";
import { userForAccessToken } from "./mock-handlers";

/** Always change and say nothing. */
const NOISE = new Set(["revision", "updatedAt"]);

/** Like the API, updates keep only the top-level fields that differ. */
export function recordAudit(
  request: Request,
  action: string,
  entityType: AuditEntityType,
  entityId: string | null,
  before: object | null,
  after: object | null,
): void {
  const user = userForAccessToken(request);
  const [old, next] = [before, after] as (Record<string, unknown> | null)[];
  const changed = (value: Record<string, unknown> | null | undefined) =>
    value && old && next
      ? Object.fromEntries(
          Object.entries(value).filter(
            ([key]) => !NOISE.has(key) && JSON.stringify(old[key]) !== JSON.stringify(next[key]),
          ),
        )
      : (value ?? null);
  mockStore().audit.unshift({
    id: crypto.randomUUID(),
    occurredAt: new Date().toISOString(),
    actor: { type: "user", userId: user?.id ?? null, email: user?.email ?? null },
    action,
    entityType,
    entityId,
    before: changed(old) as AuditEntry["before"],
    after: changed(next) as AuditEntry["after"],
    requestId: "mock",
  });
}
