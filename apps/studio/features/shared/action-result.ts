import { ApiError, userMessageFor } from "@/lib/api/errors";

/** Serializable outcome of a Server Action that calls the admin API. */
export type ActionResult<T = undefined> =
  | { ok: true; data: T }
  | {
      ok: false;
      kind: "validation" | "conflict" | "duplicate" | "forbidden" | "expired" | "error";
      message: string;
      /** Field paths in react-hook-form notation, e.g. `translations.0.value`. */
      fieldErrors?: Record<string, string>;
    };

/** `translations[0].value` → `translations.0.value` */
export function toFormPath(field: string): string {
  return field.replace(/\[(\d+)\]/g, ".$1");
}

export function failureFrom(error: unknown): Extract<ActionResult, { ok: false }> {
  if (!(error instanceof ApiError))
    return { ok: false, kind: "error", message: userMessageFor(error) };
  switch (error.status) {
    case 401:
      return { ok: false, kind: "expired", message: userMessageFor(error) };
    case 403:
      return { ok: false, kind: "forbidden", message: error.message || userMessageFor(error) };
    case 409:
      return { ok: false, kind: "duplicate", message: error.message };
    case 412:
      return { ok: false, kind: "conflict", message: userMessageFor(error) };
    case 422: {
      const fieldErrors: Record<string, string> = {};
      for (const issue of error.details ?? []) {
        if (issue.field && !fieldErrors[toFormPath(issue.field)])
          fieldErrors[toFormPath(issue.field)] = issue.message;
      }
      return { ok: false, kind: "validation", message: "Some fields need attention.", fieldErrors };
    }
    default:
      return { ok: false, kind: "error", message: userMessageFor(error) };
  }
}
