import type { Metadata } from "next";
import { connection } from "next/server";
import { Suspense } from "react";

import { Alert } from "@/components/ui/alert";
import { LoadingState } from "@/components/ui/states";
import { LoginForm } from "@/features/auth/login-form";
import { getServerEnv } from "@/lib/env";
import { MOCK_ACCOUNTS, MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";

export const metadata: Metadata = { title: "Sign in" };

export default function LoginPage({ searchParams }: PageProps<"/login">) {
  return (
    <main className="flex min-h-screen items-center justify-center bg-paper px-4 py-12">
      <div className="w-full max-w-sm">
        <p className="text-xs font-semibold tracking-[0.18em] text-chinar-700 uppercase">
          Kashir Words
        </p>
        <h1 className="mt-1 text-2xl font-semibold tracking-tight text-ink-900">
          Sign in to Studio
        </h1>
        <p className="mt-1 text-sm text-ink-600">
          For authorised editors, reviewers and publishers.
        </p>
        <div className="mt-6 rounded-lg border border-ink-200 bg-white p-6 shadow-sm">
          <Suspense fallback={<LoadingState />}>
            <LoginPanel searchParams={searchParams} />
          </Suspense>
        </div>
      </div>
    </main>
  );
}

async function LoginPanel({ searchParams }: { searchParams: PageProps<"/login">["searchParams"] }) {
  const params = await searchParams;
  const first = (value: string | string[] | undefined) => (Array.isArray(value) ? value[0] : value);
  const reason = first(params.reason);
  const signedOut = first(params.signedOut);

  return (
    <div className="flex flex-col gap-4">
      {reason === "expired" && (
        <Alert tone="warning">Your session expired. Please sign in again.</Alert>
      )}
      {signedOut && <Alert tone="success">You have signed out.</Alert>}
      <LoginForm next={first(params.next)} />
      <MockAccountsHint />
    </div>
  );
}

/** Mock mode only: lists the fake accounts so the mock can be exercised. */
async function MockAccountsHint() {
  await connection();
  if (getServerEnv().STUDIO_API_MODE !== "mock") return null;
  return (
    <div className="rounded-md border border-mock-400 bg-warning-50 p-3 text-xs text-ink-800">
      <p className="font-semibold">Mock accounts (password: {MOCK_PASSWORD})</p>
      <ul className="mt-1 list-disc pl-4">
        {MOCK_ACCOUNTS.map((account) => (
          <li key={account.id}>
            <code>{account.email}</code> — {account.roles.join(", ")}
          </li>
        ))}
      </ul>
    </div>
  );
}
