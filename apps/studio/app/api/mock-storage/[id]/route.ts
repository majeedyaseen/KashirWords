/**
 * MOCK ONLY: in-memory stand-in for presigned object-storage URLs, used by STUDIO_API_MODE=mock.
 * Answers 404 in live mode. PUT needs the one-time token and the exact upload headers from the mock
 * upload intent; GET serves verified uploads for preview. No session involved, like a real presigned URL.
 */
import { readServerEnv } from "@/lib/env-runtime";
import { MAX_ASSET_BYTES } from "@/lib/assets/policy";
import { mockUploadHeaders } from "@/lib/mocks/mock-asset-handlers";
import { mockStore } from "@/lib/mocks/mock-content-store";

function mockMode(): boolean {
  try {
    return readServerEnv().STUDIO_API_MODE === "mock";
  } catch {
    return false;
  }
}

const notFound = () => new Response("Not found", { status: 404 });

export async function PUT(request: Request, { params }: RouteContext<"/api/mock-storage/[id]">) {
  if (!mockMode()) return notFound();
  const { id } = await params;
  const store = mockStore();
  const token = new URL(request.url).searchParams.get("token");
  const asset = store.assets.get(id);
  if (!asset || asset.status !== "pendingUpload" || !token || store.uploadTokens.get(id) !== token)
    return new Response("Forbidden", { status: 403 });
  for (const [name, value] of Object.entries(mockUploadHeaders(asset)))
    if (request.headers.get(name) !== value) return new Response("Forbidden", { status: 403 });
  const bytes = new Uint8Array(await request.arrayBuffer());
  if (bytes.length > MAX_ASSET_BYTES) return new Response("Too large", { status: 413 });
  store.blobs.set(id, bytes);
  return new Response(null, { status: 200 });
}

export async function GET(_request: Request, { params }: RouteContext<"/api/mock-storage/[id]">) {
  if (!mockMode()) return notFound();
  const { id } = await params;
  const store = mockStore();
  const asset = store.assets.get(id);
  const bytes = store.blobs.get(id);
  if (!asset || asset.status !== "ready" || !bytes) return notFound();
  return new Response(bytes.slice(), {
    headers: {
      "Content-Type": asset.mimeType,
      "Content-Length": String(bytes.length),
      "Cache-Control": "private, no-store",
      "X-Content-Type-Options": "nosniff",
    },
  });
}
