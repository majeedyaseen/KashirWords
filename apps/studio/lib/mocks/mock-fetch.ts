/**
 * MOCK ONLY. A `fetch` that answers from the MSW handlers in-process instead of the network.
 * Endpoints the mock does not implement answer 501 so nothing silently pretends to work.
 */
import { getResponse } from "msw";

import type { ApiErrorBody } from "@/lib/api/types";

import { createMockAssetHandlers } from "./mock-asset-handlers";
import { createMockContentHandlers } from "./mock-content-handlers";
import { createMockLessonHandlers } from "./mock-lesson-handlers";
import { createMockHandlers } from "./mock-handlers";
import { createMockPublishingHandlers } from "./mock-publishing-handlers";

export function createMockFetch(
  baseUrl: string,
  options: { accessTtlSeconds: number },
): typeof fetch {
  const handlers = [
    ...createMockHandlers(baseUrl, options),
    ...createMockContentHandlers(baseUrl),
    ...createMockAssetHandlers(baseUrl),
    ...createMockLessonHandlers(baseUrl),
    ...createMockPublishingHandlers(baseUrl),
  ];

  return async (input, init) => {
    const request = new Request(input, init);
    const response = await getResponse(handlers, request);
    if (response) return response;
    const body: ApiErrorBody = {
      code: "not_implemented_in_mock",
      message: `Mock mode does not implement ${request.method} ${new URL(request.url).pathname}.`,
      requestId: "mock",
    };
    return Response.json(body, { status: 501 });
  };
}
