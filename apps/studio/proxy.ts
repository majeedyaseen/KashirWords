import { NextResponse, type NextRequest } from "next/server";

import { apiClientForEnv } from "@/lib/api/factory";
import { createRefreshCoordinator, rotateSession } from "@/lib/auth/flows";
import { safeNextPath } from "@/lib/auth/redirects";
import {
  SESSION_COOKIE,
  isAccessTokenExpiring,
  sealSession,
  sessionCookieOptions,
  unsealSession,
} from "@/lib/auth/session-core";
import { EnvError } from "@/lib/env-schema";
import { readServerEnv } from "@/lib/env-runtime";

/**
 * Optimistic auth gate and token refresher for every Studio page (including Server Action
 * POSTs to those pages). Pages and actions still verify the session themselves (lib/auth/dal).
 *
 * - No/invalid session on a Studio page → /login?next=…
 * - Access token about to expire → rotate the refresh token once, write the new sealed cookie
 *   to both the response and the forwarded request so this render already uses it.
 * - Refresh rejected → clear the cookie and send the editor to /login?reason=expired.
 */
const refresh = createRefreshCoordinator((session) =>
  rotateSession(apiClientForEnv(readServerEnv()), session),
);

export async function proxy(request: NextRequest) {
  let env;
  try {
    env = readServerEnv();
  } catch (error) {
    const issues = error instanceof EnvError ? error.issues : ["Unknown configuration error"];
    return new NextResponse(
      `Kashir Words Studio is not configured correctly:\n- ${issues.join("\n- ")}\n\nSee apps/studio/.env.example.`,
      { status: 503, headers: { "content-type": "text/plain; charset=utf-8" } },
    );
  }

  const { pathname, search } = request.nextUrl;
  const isLogin = pathname === "/login";
  const session = await unsealSession(
    request.cookies.get(SESSION_COOKIE)?.value,
    env.STUDIO_SESSION_SECRET,
  );

  if (isLogin) {
    // `reason` is set when a page found the session unusable; let the editor sign in again.
    if (session && !request.nextUrl.searchParams.has("reason")) {
      return NextResponse.redirect(
        new URL(safeNextPath(request.nextUrl.searchParams.get("next")), request.url),
      );
    }
    return NextResponse.next();
  }

  if (!session) {
    const login = new URL("/login", request.url);
    if (pathname !== "/") login.searchParams.set("next", `${pathname}${search}`);
    const response = NextResponse.redirect(login);
    if (request.cookies.has(SESSION_COOKIE)) response.cookies.delete(SESSION_COOKIE);
    return response;
  }

  if (!isAccessTokenExpiring(session)) return NextResponse.next();

  let rotated;
  try {
    rotated = await refresh(session);
  } catch {
    // API unreachable or 5xx: keep the current cookie; pages will report the API error.
    return NextResponse.next();
  }

  if (!rotated) {
    const response = NextResponse.redirect(new URL("/login?reason=expired", request.url));
    response.cookies.delete(SESSION_COOKIE);
    return response;
  }

  const sealed = await sealSession(rotated, env.STUDIO_SESSION_SECRET);
  request.cookies.set(SESSION_COOKIE, sealed);
  const response = NextResponse.next({ request: { headers: request.headers } });
  response.cookies.set(SESSION_COOKIE, sealed, sessionCookieOptions());
  return response;
}

export const config = {
  matcher: [
    // Everything except Next internals, static files and the Studio's own API routes.
    "/((?!_next/static|_next/image|api/|favicon.ico|robots.txt|.*\\.(?:png|jpg|jpeg|svg|ico|webp)$).*)",
  ],
};
