"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";

import { Button } from "@/components/ui/button";
import { FormField } from "@/components/ui/form-field";
import { Input } from "@/components/ui/input";
import type { Asset } from "@/lib/api/types";

import { updateAltTextAction } from "./actions";

/** Alt text belongs to the image, so it is saved on its own, not with the word. */
export function AltTextEditor({
  asset,
  name,
  onSaved,
}: {
  asset: Asset;
  name: string;
  onSaved: (asset: Asset) => void;
}) {
  const router = useRouter();
  const [value, setValue] = useState(asset.altText ?? "");
  const [error, setError] = useState<string>();
  const [pending, startTransition] = useTransition();
  const dirty = value.trim() !== (asset.altText ?? "");

  function save() {
    if (!dirty || pending) return;
    setError(undefined);
    startTransition(async () => {
      const result = await updateAltTextAction(asset.id, value);
      if (result.ok) onSaved(result.data);
      else if (result.kind === "expired") router.push("/login?reason=expired");
      else setError(result.fieldErrors?.altText ?? result.message);
    });
  }

  return (
    <div className="flex items-start gap-2">
      <FormField
        label={`Alt text for ${name}`}
        hint={
          asset.altText
            ? "Saved with the image, separately from the word."
            : "None yet. Describe the picture for learners who cannot see it."
        }
        error={error}
        className="min-w-0 flex-1"
      >
        <Input
          value={value}
          maxLength={500}
          onChange={(event) => setValue(event.target.value)}
          onKeyDown={(event) => {
            if (event.key !== "Enter") return;
            event.preventDefault(); // Enter would submit the surrounding word form.
            save();
          }}
        />
      </FormField>
      <Button
        size="sm"
        variant="secondary"
        className="mt-7.5 shrink-0"
        disabled={!dirty}
        loading={pending}
        onClick={save}
      >
        Save alt text
      </Button>
    </div>
  );
}
