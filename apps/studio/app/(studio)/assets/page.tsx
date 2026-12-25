import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { AssetsTable } from "@/features/assets/assets-table";

export const metadata: Metadata = { title: "Assets" };

export default function AssetsPage({ searchParams }: PageProps<"/assets">) {
  return (
    <div className="max-w-6xl">
      <h1 className="text-2xl font-semibold tracking-tight">Assets</h1>
      <p className="mt-1 text-sm text-ink-600">
        Pronunciation recordings and images. Files are checksum-verified by the server and never
        changed in place: replacing one (from a word&apos;s editor) creates a new version.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading assets…" />}>
          <AssetsTable searchParams={searchParams} />
        </Suspense>
      </div>
    </div>
  );
}
