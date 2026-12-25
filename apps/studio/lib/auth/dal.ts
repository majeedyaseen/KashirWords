import "server-only";

import { redirect } from "next/navigation";
import { cache } from "react";

import type { AdminUser } from "@/lib/api/types";

import { readSession } from "./session";
import type { Session } from "./session-core";

/**
 * Data Access Layer: every server read of the signed-in editor goes through here.
 * `proxy.ts` keeps the access token fresh; this only verifies there is a session.
 */
export const requireSession = cache(async (): Promise<Session> => {
  const session = await readSession();
  if (!session) redirect("/login");
  return session;
});

export type CurrentUser = Pick<AdminUser, "id" | "email" | "displayName" | "roles">;

/** The narrow user object that may be passed to Client Components (never the tokens). */
export async function getCurrentUser(): Promise<CurrentUser> {
  const { user } = await requireSession();
  return { id: user.id, email: user.email, displayName: user.displayName, roles: user.roles };
}
