import { sealData, unsealData } from "iron-session";

import type { AdminUser } from "@/lib/api/types";

/** Everything the Studio keeps about a signed-in editor. Lives only in a sealed httpOnly cookie. */
export interface Session {
  accessToken: string;
  /** ISO-8601, from the API's TokenPair. */
  accessTokenExpiresAt: string;
  refreshToken: string;
  user: AdminUser;
}

export const SESSION_COOKIE = "kw_studio_session";
/** Upper bound for the cookie; the API decides when the refresh token actually expires. */
export const SESSION_MAX_AGE_SECONDS = 14 * 24 * 60 * 60;
/** Refresh this long before the access token expires. */
export const REFRESH_SKEW_MS = 30_000;

export function sessionCookieOptions() {
  return {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax" as const,
    path: "/",
    maxAge: SESSION_MAX_AGE_SECONDS,
  };
}

export async function sealSession(session: Session, secret: string): Promise<string> {
  return sealData(session, { password: secret, ttl: SESSION_MAX_AGE_SECONDS });
}

/** Returns null for a missing, tampered, expired or malformed cookie. */
export async function unsealSession(
  sealed: string | undefined,
  secret: string,
): Promise<Session | null> {
  if (!sealed) return null;
  try {
    const data = await unsealData<Partial<Session>>(sealed, {
      password: secret,
      ttl: SESSION_MAX_AGE_SECONDS,
    });
    if (
      typeof data.accessToken === "string" &&
      typeof data.refreshToken === "string" &&
      typeof data.accessTokenExpiresAt === "string" &&
      data.user &&
      Array.isArray(data.user.roles)
    ) {
      return data as Session;
    }
    return null;
  } catch {
    return null;
  }
}

export function isAccessTokenExpiring(session: Session, now = Date.now()): boolean {
  const expiresAt = Date.parse(session.accessTokenExpiresAt);
  return Number.isNaN(expiresAt) || expiresAt - REFRESH_SKEW_MS <= now;
}
