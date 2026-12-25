import "server-only";

import { cookies } from "next/headers";
import { connection } from "next/server";
import { cache } from "react";

import { getServerEnv } from "@/lib/env";

import {
  SESSION_COOKIE,
  sealSession,
  sessionCookieOptions,
  unsealSession,
  type Session,
} from "./session-core";

/** Reads and unseals the session cookie once per request. */
export const readSession = cache(async (): Promise<Session | null> => {
  // Unsealing checks the seal's expiry against the clock, so it must run per request.
  await connection();
  const sealed = (await cookies()).get(SESSION_COOKIE)?.value;
  return unsealSession(sealed, getServerEnv().STUDIO_SESSION_SECRET);
});

/** Server Actions and Route Handlers only (cookies cannot be set while rendering). */
export async function writeSession(session: Session): Promise<void> {
  const sealed = await sealSession(session, getServerEnv().STUDIO_SESSION_SECRET);
  (await cookies()).set(SESSION_COOKIE, sealed, sessionCookieOptions());
}

export async function clearSession(): Promise<void> {
  (await cookies()).delete(SESSION_COOKIE);
}
