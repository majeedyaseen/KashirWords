/** MOCK ONLY. Response helpers shared by the mock handlers (error bodies, ETag, If-Match, pages). */
import type { ApiErrorBody, ContentStatus, ValidationIssue } from "@/lib/api/types";

export function error(
  status: number,
  code: string,
  message: string,
  details?: ValidationIssue[],
): Response {
  return Response.json(
    { code, message, requestId: "mock", ...(details && { details }) } satisfies ApiErrorBody,
    { status },
  );
}

export const unauthorized = () => error(401, "unauthorized", "Not signed in.");

export const unprocessable = (details: ValidationIssue[]) =>
  error(422, "validation_failed", "Some fields are not valid.", details);

export const issue = (
  field: string,
  message: string,
  entityType: ValidationIssue["entityType"],
): ValidationIssue => ({ severity: "error", code: "invalid_value", message, field, entityType });

/** An editable entity with its `ETag: "<revision>"`. */
export function entity<T extends { revision: number }>(body: T, status = 200): Response {
  return Response.json(body, { status, headers: { ETag: `"${body.revision}"` } });
}

/** 428 without If-Match, 412 unless it is exactly `"<revision>"`; undefined when it matches. */
export function ifMatchFailure(request: Request, revision: number): Response | undefined {
  const sent = request.headers.get("if-match");
  if (!sent) return error(428, "precondition_required", "Send the entity's ETag in If-Match.");
  if (sent !== `"${revision}"`)
    return error(412, "precondition_failed", "This item was changed by someone else.");
  return undefined;
}

/** Omitted status means draft, except that an archived item stays archived. */
export function resolveStatus(
  requested: "draft" | "archived" | undefined,
  current?: ContentStatus,
): ContentStatus {
  return requested ?? (current === "archived" ? "archived" : "draft");
}

/** `?limit=` and an opaque `?cursor=` (an offset here). */
export function page<T>(all: T[], params: URLSearchParams) {
  const limit = Math.min(Math.max(Number(params.get("limit") ?? 50) || 50, 1), 200);
  const offset = Number(Buffer.from(params.get("cursor") ?? "", "base64url").toString()) || 0;
  const end = offset + limit;
  return {
    items: all.slice(offset, end),
    nextCursor: end < all.length ? Buffer.from(String(end)).toString("base64url") : null,
  };
}
