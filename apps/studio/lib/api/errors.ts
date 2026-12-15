import type { ApiErrorBody } from "./types";

/** An error response from the Kashir Words API, normalised. */
export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly details: ApiErrorBody["details"] = undefined,
    public readonly requestId: string | undefined = undefined,
  ) {
    super(message);
    this.name = "ApiError";
  }

  static from(status: number, body: unknown): ApiError {
    if (isErrorBody(body)) {
      return new ApiError(status, body.code, body.message, body.details, body.requestId);
    }
    return new ApiError(status, statusCode(status), defaultMessage(status));
  }
}

function isErrorBody(body: unknown): body is ApiErrorBody {
  return (
    typeof body === "object" &&
    body !== null &&
    typeof (body as Record<string, unknown>).code === "string" &&
    typeof (body as Record<string, unknown>).message === "string"
  );
}

function statusCode(status: number): string {
  if (status === 401) return "unauthorized";
  if (status === 403) return "forbidden";
  if (status === 404) return "not_found";
  if (status === 409 || status === 412) return "conflict";
  if (status === 429) return "rate_limited";
  return status >= 500 ? "server_error" : "request_failed";
}

function defaultMessage(status: number): string {
  return `The API responded with HTTP ${status}.`;
}

/** Message safe to show an editor. Never includes tokens or raw bodies. */
export function userMessageFor(error: unknown): string {
  if (error instanceof ApiError) {
    switch (error.status) {
      case 401:
        return "Your session has expired. Please sign in again.";
      case 403:
        return "You do not have permission to do this. Ask a Super Admin if you need access.";
      case 404:
        return "This item no longer exists.";
      case 409:
      case 412:
        return "Someone else changed this item. Reload to see the latest version.";
      case 429:
        return "Too many attempts. Wait a moment and try again.";
      default:
        return error.status >= 500
          ? "The Kashir Words API had a problem. Try again shortly."
          : error.message;
    }
  }
  return "The Kashir Words API could not be reached. Check that it is running.";
}
