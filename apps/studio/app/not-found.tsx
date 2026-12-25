import Link from "next/link";

export default function NotFound() {
  return (
    <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center gap-3 px-6">
      <h1 className="text-xl font-semibold">Page not found</h1>
      <p className="text-sm text-ink-600">
        This Studio section does not exist or is not implemented yet.
      </p>
      <Link href="/dashboard" className="text-sm font-medium text-chinar-700 underline">
        Back to the dashboard
      </Link>
    </main>
  );
}
