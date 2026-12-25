import { ApiError, userMessageFor } from "@/lib/api/errors";

import { ErrorState, ForbiddenState } from "./states";

/** Renders a failed API call: 403 → ForbiddenState, everything else → ErrorState with a safe message. */
export function ApiErrorView({ error, title }: { error: unknown; title?: string }) {
  if (error instanceof ApiError && error.status === 403) return <ForbiddenState />;
  return (
    <ErrorState
      title={title ?? "Could not load this page"}
      description={
        <>
          {userMessageFor(error)}
          {error instanceof ApiError && error.requestId && (
            <span className="mt-1 block font-mono text-xs">Request: {error.requestId}</span>
          )}
        </>
      }
    />
  );
}
