import { describe, expect, it, vi } from "vitest";

import { createApiClient } from "@/lib/api/client";

describe("createApiClient", () => {
  it("sends typed requests to paths under the configured /v1 base URL", async () => {
    // Test double for fetch; this is not a mock backend and is never used outside tests.
    const fetchSpy = vi.fn<typeof fetch>(async () =>
      Response.json({ error: { code: "unauthorized", message: "No token" } }, { status: 401 }),
    );
    const client = createApiClient({ baseUrl: "http://localhost:8080/v1", fetch: fetchSpy });

    const { response } = await client.GET("/auth/me");

    expect(response.status).toBe(401);
    const request = fetchSpy.mock.calls[0]![0] as Request;
    expect(request.url).toBe("http://localhost:8080/v1/auth/me");
    expect(request.method).toBe("GET");
  });
});
