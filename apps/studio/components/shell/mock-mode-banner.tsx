import { connection } from "next/server";

import { getServerEnv } from "@/lib/env";

/** Persistent, unmissable marker for STUDIO_API_MODE=mock. Never shown in live mode. */
export async function MockModeBanner() {
  await connection();
  let mock = false;
  try {
    mock = getServerEnv().STUDIO_API_MODE === "mock";
  } catch {
    return null;
  }
  if (!mock) return null;
  return (
    <div
      role="status"
      className="sticky top-0 z-30 bg-mock-400 px-4 py-1.5 text-center text-sm font-semibold text-ink-950"
    >
      MOCK DATA — not connected to the backend
    </div>
  );
}
