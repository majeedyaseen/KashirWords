import { connection } from "next/server";

import { EnvError, type ServerEnv } from "@/lib/env-schema";
import { getServerEnv } from "@/lib/env";

type ConfigResult = { ok: true; env: ServerEnv } | { ok: false; message: string };

function readConfig(): ConfigResult {
  try {
    return { ok: true, env: getServerEnv() };
  } catch (error) {
    return {
      ok: false,
      message: error instanceof EnvError ? error.issues.join("; ") : "Unknown error",
    };
  }
}

/**
 * Shows which API the Studio is configured to talk to. Read per request so the value
 * comes from the runtime environment, not from build time. Does not call the API.
 */
export async function ApiConfigStatus() {
  await connection();
  const config = readConfig();

  if (!config.ok) {
    return (
      <p role="alert" className="text-xs text-chinar-300">
        Configuration error: {config.message}. See <code className="font-mono">.env.example</code>.
      </p>
    );
  }

  return (
    <p className="text-xs text-ink-400">
      API: <code className="font-mono text-ink-300">{config.env.STUDIO_API_BASE_URL}</code>
      <br />
      <span>Not connected yet — sign-in arrives in S1.</span>
    </p>
  );
}
