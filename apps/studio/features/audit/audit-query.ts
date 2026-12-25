import { ENTITY_LABELS } from "@/features/publishing/issues";
import type { AuditEntityType, AuditQuery } from "@/lib/api/types";

const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

/** URL search params → GET /admin/audit-log query (unknown values are dropped). */
export function auditQueryFrom(params: Record<string, string | string[] | undefined>): AuditQuery {
  const one = (key: string) => (typeof params[key] === "string" ? params[key] : undefined);
  const entityType = (Object.keys(ENTITY_LABELS) as AuditEntityType[]).find(
    (type) => type === one("entityType"),
  );
  const id = one("entityId");
  const cursor = one("cursor");
  return {
    ...(entityType && { entityType }),
    ...(id && UUID.test(id) && { entityId: id }),
    ...(cursor && { cursor }),
  };
}

export function auditHref({ entityType, entityId, cursor }: AuditQuery): string {
  const params = new URLSearchParams();
  if (entityType) params.set("entityType", entityType);
  if (entityId) params.set("entityId", entityId);
  if (cursor) params.set("cursor", cursor);
  return params.size ? `/audit-log?${params}` : "/audit-log";
}

/** `learningPath.rolledBack` → `Learning path rolled back` */
export function actionLabel(action: string): string {
  const words = action
    .replace(/\./g, " ")
    .replace(/([a-z])([A-Z])/g, "$1 $2")
    .toLowerCase();
  return words.charAt(0).toUpperCase() + words.slice(1);
}
