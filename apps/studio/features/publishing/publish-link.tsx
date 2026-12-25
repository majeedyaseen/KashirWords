"use client";

import Link from "next/link";

import { Button, buttonVariants } from "@/components/ui/button";

/** From an editor to the Publishing page. Only saved work can be checked, so save first. */
export function PublishLink({ saved }: { saved: boolean }) {
  const label = "Check and publish";
  if (!saved)
    return (
      <span className="ml-auto flex items-center gap-2">
        <span className="text-xs text-ink-600">Save first to check and publish.</span>
        <Button variant="ghost" disabled>
          {label}
        </Button>
      </span>
    );
  return (
    <Link href="/publishing" className={buttonVariants({ variant: "ghost", className: "ml-auto" })}>
      {label}
    </Link>
  );
}
