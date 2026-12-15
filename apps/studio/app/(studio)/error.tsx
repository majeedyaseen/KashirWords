"use client";

import { Button } from "@/components/ui/button";
import { ErrorState } from "@/components/ui/states";

export default function StudioError({
  error,
  reset,
}: {
  error: Error & { digest?: string };
  reset: () => void;
}) {
  return (
    <ErrorState
      description={
        <>
          This page could not be displayed.
          {error.digest && (
            <span className="mt-1 block font-mono text-xs">Reference: {error.digest}</span>
          )}
        </>
      }
      action={
        <Button variant="secondary" onClick={reset}>
          Try again
        </Button>
      }
    />
  );
}
