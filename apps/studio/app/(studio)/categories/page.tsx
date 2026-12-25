import type { Metadata } from "next";
import { Suspense } from "react";

import { LoadingState } from "@/components/ui/states";
import { CategoriesTable } from "@/features/categories/categories-table";

export const metadata: Metadata = { title: "Categories" };

export default function CategoriesPage() {
  return (
    <div className="max-w-5xl">
      <h1 className="text-2xl font-semibold tracking-tight">Categories</h1>
      <p className="mt-1 text-sm text-ink-600">
        Group words into the units learners see. Order, titles and themes are published with the
        next content version.
      </p>
      <div className="mt-6">
        <Suspense fallback={<LoadingState label="Loading categories…" />}>
          <CategoriesTable />
        </Suspense>
      </div>
    </div>
  );
}
