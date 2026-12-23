// @vitest-environment node
import { describe, expect, it, vi } from "vitest";

import { createApiClient } from "@/lib/api/client";
import { ApiError } from "@/lib/api/errors";
import { createRefreshCoordinator, rotateSession, signIn, signOut } from "@/lib/auth/flows";
import type { Session } from "@/lib/auth/session-core";
import { MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

const BASE = "http://localhost:8080/v1";
const mockClient = (accessTtlSeconds = 900) =>
  createApiClient({ baseUrl: BASE, fetch: createMockFetch(BASE, { accessTtlSeconds }) });

describe("auth flows against the opt-in mock API", () => {
  it("signs in, loading the user and roles from /auth/me", async () => {
    const session = await signIn(mockClient(), {
      email: "editor@mock.kashirwords.test",
      password: MOCK_PASSWORD,
    });
    expect(session.user.roles).toEqual(["contentEditor"]);
    expect(session.accessToken).toMatch(/^mock\.access\./);
    expect(Date.parse(session.accessTokenExpiresAt)).toBeGreaterThan(Date.now());
  });

  it("rejects wrong credentials with a 401 ApiError carrying the contract error body", async () => {
    const attempt = signIn(mockClient(), {
      email: "editor@mock.kashirwords.test",
      password: "wrong",
    });
    await expect(attempt).rejects.toBeInstanceOf(ApiError);
    await expect(attempt).rejects.toMatchObject({ status: 401, code: "invalid_credentials" });
  });

  it("rotates the refresh token and returns null when the API rejects it", async () => {
    const client = mockClient();
    const session = await signIn(client, {
      email: "publisher@mock.kashirwords.test",
      password: MOCK_PASSWORD,
    });
    const rotated = await rotateSession(client, session);
    expect(rotated?.refreshToken).not.toBe(session.refreshToken);
    expect(rotated?.user.email).toBe("publisher@mock.kashirwords.test");
    expect(await rotateSession(client, { ...session, refreshToken: "garbage" })).toBeNull();
  });

  it("signs out without throwing even if the API is unreachable", async () => {
    const session = await signIn(mockClient(), {
      email: "editor@mock.kashirwords.test",
      password: MOCK_PASSWORD,
    });
    const offline = createApiClient({
      baseUrl: BASE,
      fetch: async () => Promise.reject(new TypeError("offline")),
    });
    await expect(signOut(offline, session)).resolves.toBeUndefined();
  });

  it("answers 501 for endpoints the mock does not implement", async () => {
    const { response, error } = await mockClient().GET("/admin/content/publications");
    expect(response.status).toBe(501);
    expect(error).toMatchObject({ code: "not_implemented_in_mock" });
  });
});

describe("createRefreshCoordinator", () => {
  const session = { refreshToken: "r1" } as Session;

  it("shares one rotation between concurrent requests with the same refresh token", async () => {
    const rotate = vi.fn(async () => ({ ...session, refreshToken: "r2" }));
    const refresh = createRefreshCoordinator(rotate);
    const [a, b] = await Promise.all([refresh(session), refresh(session)]);
    expect(rotate).toHaveBeenCalledTimes(1);
    expect(a).toBe(b);
    // A straggler still carrying the old cookie gets the same result, not a second rotation.
    expect(await refresh(session)).toBe(a);
    expect(rotate).toHaveBeenCalledTimes(1);
  });

  it("forgets failed rotations so a later request can retry", async () => {
    const rotate = vi.fn().mockRejectedValueOnce(new Error("down")).mockResolvedValueOnce(null);
    const refresh = createRefreshCoordinator(rotate);
    await expect(refresh(session)).rejects.toThrow("down");
    await Promise.resolve();
    expect(await refresh(session)).toBeNull();
    expect(rotate).toHaveBeenCalledTimes(2);
  });
});
