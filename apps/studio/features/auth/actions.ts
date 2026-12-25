"use server";

import { redirect } from "next/navigation";

import { userMessageFor, ApiError } from "@/lib/api/errors";
import { getApiClient } from "@/lib/api/server";
import { signIn, signOut } from "@/lib/auth/flows";
import { safeNextPath } from "@/lib/auth/redirects";
import { clearSession, readSession, writeSession } from "@/lib/auth/session";

import { loginSchema, type LoginResult } from "./login-schema";

export async function loginAction(input: unknown, next?: string): Promise<LoginResult> {
  const parsed = loginSchema.safeParse(input);
  if (!parsed.success) {
    const fieldErrors: LoginResult["fieldErrors"] = {};
    for (const issue of parsed.error.issues) {
      const key = issue.path[0];
      if ((key === "email" || key === "password") && !fieldErrors[key]) {
        fieldErrors[key] = issue.message;
      }
    }
    return { ok: false, message: "Check the highlighted fields.", fieldErrors };
  }

  try {
    const session = await signIn(getApiClient(), parsed.data);
    await writeSession(session);
  } catch (error) {
    if (error instanceof ApiError && error.status === 401) {
      return { ok: false, message: "Email or password is incorrect." };
    }
    return { ok: false, message: userMessageFor(error) };
  }

  redirect(safeNextPath(next));
}

export async function logoutAction(): Promise<void> {
  const session = await readSession();
  if (session) await signOut(getApiClient(), session);
  await clearSession();
  redirect("/login?signedOut=1");
}
