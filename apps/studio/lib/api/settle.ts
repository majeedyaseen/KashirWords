import "server-only";

import { redirect } from "next/navigation";

import { ApiError } from "./errors";

export type Settled<T> = { ok: true; data: T } | { ok: false; error: unknown };

/**
 * Awaits an admin API call for a Server Component. An expired/revoked session (401) sends the
 * editor to sign in again; every other failure is returned for the page to render honestly.
 */
export async function settle<T>(promise: Promise<T>): Promise<Settled<T>> {
  try {
    return { ok: true, data: await promise };
  } catch (error) {
    if (error instanceof ApiError && error.status === 401) redirect("/login?reason=expired");
    return { ok: false, error };
  }
}
