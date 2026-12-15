/**
 * MOCK ONLY. MSW request handlers for the auth endpoints of contracts/openapi.yaml, used when
 * STUDIO_API_MODE=mock. Responses are typed against the generated contract types.
 *
 * Tokens are stateless and self-describing (`mock.access.<base64url json>`), so every server
 * module instance (proxy, server actions, rendering) agrees on them without shared state.
 * Limitation: the mock rotates refresh tokens but does not detect reuse — the real API does.
 */
import { http } from "msw";

import type { AdminUser, ApiErrorBody, TokenPair } from "@/lib/api/types";

import { MOCK_ACCOUNTS, MOCK_PASSWORD } from "./mock-accounts";

const REFRESH_TTL_SECONDS = 14 * 24 * 60 * 60;

interface TokenClaims {
  sub: string;
  exp: number;
  jti: string;
}

function encode(kind: "access" | "refresh", claims: TokenClaims): string {
  return `mock.${kind}.${Buffer.from(JSON.stringify(claims)).toString("base64url")}`;
}

function decode(kind: "access" | "refresh", token: string | null | undefined): TokenClaims | null {
  const prefix = `mock.${kind}.`;
  if (!token?.startsWith(prefix)) return null;
  try {
    const claims = JSON.parse(Buffer.from(token.slice(prefix.length), "base64url").toString());
    if (typeof claims.sub !== "string" || typeof claims.exp !== "number") return null;
    return claims.exp * 1000 > Date.now() ? (claims as TokenClaims) : null;
  } catch {
    return null;
  }
}

function issueTokens(user: AdminUser, accessTtlSeconds: number): TokenPair {
  const now = Math.floor(Date.now() / 1000);
  const exp = now + accessTtlSeconds;
  return {
    accessToken: encode("access", { sub: user.id, exp, jti: crypto.randomUUID() }),
    accessTokenExpiresAt: new Date(exp * 1000).toISOString(),
    refreshToken: encode("refresh", {
      sub: user.id,
      exp: now + REFRESH_TTL_SECONDS,
      jti: crypto.randomUUID(),
    }),
  };
}

export function error(status: number, code: string, message: string) {
  return Response.json({ code, message, requestId: "mock" } satisfies ApiErrorBody, { status });
}

export function userForAccessToken(request: Request): AdminUser | undefined {
  const token = request.headers.get("authorization")?.replace(/^Bearer /, "");
  const claims = decode("access", token);
  return claims ? MOCK_ACCOUNTS.find((account) => account.id === claims.sub) : undefined;
}

export function createMockHandlers(baseUrl: string, options: { accessTtlSeconds: number }) {
  const url = (path: string) => `${baseUrl}${path}`;

  return [
    http.post(url("/auth/login"), async ({ request }) => {
      const body = (await request.json().catch(() => null)) as {
        email?: string;
        password?: string;
      } | null;
      const user = MOCK_ACCOUNTS.find(
        (account) => account.email === body?.email?.trim().toLowerCase(),
      );
      if (!user || body?.password !== MOCK_PASSWORD) {
        return error(401, "invalid_credentials", "Email or password is incorrect.");
      }
      return Response.json(issueTokens(user, options.accessTtlSeconds) satisfies TokenPair);
    }),

    http.post(url("/auth/refresh"), async ({ request }) => {
      const body = (await request.json().catch(() => null)) as { refreshToken?: string } | null;
      const claims = decode("refresh", body?.refreshToken);
      const user = claims && MOCK_ACCOUNTS.find((account) => account.id === claims.sub);
      if (!user) return error(401, "invalid_refresh_token", "Refresh token is not valid.");
      return Response.json(issueTokens(user, options.accessTtlSeconds) satisfies TokenPair);
    }),

    http.post(url("/auth/logout"), ({ request }) => {
      if (!userForAccessToken(request)) return error(401, "unauthorized", "Not signed in.");
      return new Response(null, { status: 204 });
    }),

    http.get(url("/auth/me"), ({ request }) => {
      const user = userForAccessToken(request);
      if (!user) return error(401, "unauthorized", "Not signed in.");
      return Response.json(user satisfies AdminUser);
    }),
  ];
}
