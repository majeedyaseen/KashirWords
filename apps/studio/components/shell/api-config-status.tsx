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

/** Which API the Studio's server layer talks to. Read per request; does not call the API. */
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

  if (config.env.STUDIO_API_MODE === "mock") {
    return <p className="text-xs font-medium text-mock-400">Mock API — no backend connected</p>;
  }

  return (
    <p className="text-xs text-ink-400">
      API: <code className="font-mono text-ink-300">{config.env.STUDIO_API_BASE_URL}</code>
    </p>
  );
}
