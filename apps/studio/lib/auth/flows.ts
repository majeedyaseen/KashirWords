import type { ApiClient } from "@/lib/api/client";
import { ApiError } from "@/lib/api/errors";
import type { TokenPair } from "@/lib/api/types";

import type { Session } from "./session-core";

const bearer = (token: string) => ({ Authorization: `Bearer ${token}` });

async function loadUser(client: ApiClient, tokens: TokenPair): Promise<Session> {
  const { data, error, response } = await client.GET("/auth/me", {
    headers: bearer(tokens.accessToken),
  });
  if (!data) throw ApiError.from(response.status, error);
  return { ...tokens, user: data };
}

/** POST /auth/login, then GET /auth/me. Throws ApiError on failure. */
export async function signIn(
  client: ApiClient,
  credentials: { email: string; password: string },
): Promise<Session> {
  const { data, error, response } = await client.POST("/auth/login", { body: credentials });
  if (!data) throw ApiError.from(response.status, error);
  return loadUser(client, data);
}

/**
 * Rotates the refresh token (POST /auth/refresh). Returns null when the API rejects the
 * refresh token (expired, revoked or reused): the editor must sign in again.
 */
export async function rotateSession(client: ApiClient, session: Session): Promise<Session | null> {
  const { data, error, response } = await client.POST("/auth/refresh", {
    body: { refreshToken: session.refreshToken },
  });
  if (response.status === 401) return null;
  if (!data) throw ApiError.from(response.status, error);
  return loadUser(client, data);
}

/** Best effort: the cookie is cleared regardless of the API's answer. */
export async function signOut(client: ApiClient, session: Session): Promise<void> {
  try {
    await client.POST("/auth/logout", { headers: bearer(session.accessToken) });
  } catch {
    // Network failure: the refresh token expires on its own; nothing else to do.
  }
}

export function authHeaders(session: Session): Record<string, string> {
  return bearer(session.accessToken);
}

/**
 * Refresh tokens are single-use and reuse revokes the whole family, so concurrent requests
 * carrying the same cookie must share one rotation. Results are kept briefly so requests that
 * still carry the old cookie get the new session instead of replaying the old token.
 * In-process only: run one Studio server instance, or put a shared store here.
 */
export function createRefreshCoordinator(
  rotate: (session: Session) => Promise<Session | null>,
  keepResultsMs = 15_000,
) {
  const inFlight = new Map<string, Promise<Session | null>>();

  return function refresh(session: Session): Promise<Session | null> {
    const key = session.refreshToken;
    const existing = inFlight.get(key);
    if (existing) return existing;

    const promise = rotate(session);
    inFlight.set(key, promise);
    promise.then(
      () => setTimeout(() => inFlight.delete(key), keepResultsMs).unref?.(),
      () => inFlight.delete(key),
    );
    return promise;
  };
}
