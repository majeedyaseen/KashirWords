// @vitest-environment node
import { describe, expect, it } from "vitest";

import {
  REFRESH_SKEW_MS,
  isAccessTokenExpiring,
  sealSession,
  unsealSession,
  type Session,
} from "@/lib/auth/session-core";

const SECRET = "s".repeat(32);
const session: Session = {
  accessToken: "access",
  accessTokenExpiresAt: new Date(Date.now() + 60_000).toISOString(),
  refreshToken: "refresh",
  user: {
    id: "00000000-0000-4000-8000-000000000002",
    email: "editor@mock.kashirwords.test",
    displayName: "Editor",
    roles: ["contentEditor"],
    isActive: true,
    revision: 1,
  },
};

describe("session cookie sealing", () => {
  it("round-trips a session and never stores tokens in clear text", async () => {
    const sealed = await sealSession(session, SECRET);
    expect(sealed).not.toContain("access");
    expect(sealed).not.toContain("editor@");
    expect(await unsealSession(sealed, SECRET)).toEqual(session);
  });

  it("returns null for missing, tampered or foreign-secret cookies", async () => {
    const sealed = await sealSession(session, SECRET);
    expect(await unsealSession(undefined, SECRET)).toBeNull();
    expect(await unsealSession(`${sealed.slice(0, -4)}AAAA`, SECRET)).toBeNull();
    expect(await unsealSession(sealed, "t".repeat(32))).toBeNull();
  });
});

describe("isAccessTokenExpiring", () => {
  it("is true within the refresh skew and for unparsable dates", () => {
    const now = Date.now();
    const at = (ms: number) => ({
      ...session,
      accessTokenExpiresAt: new Date(now + ms).toISOString(),
    });
    expect(isAccessTokenExpiring(at(REFRESH_SKEW_MS + 5_000), now)).toBe(false);
    expect(isAccessTokenExpiring(at(REFRESH_SKEW_MS - 5_000), now)).toBe(true);
    expect(isAccessTokenExpiring({ ...session, accessTokenExpiresAt: "nope" }, now)).toBe(true);
  });
});
