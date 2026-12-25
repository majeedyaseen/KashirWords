"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition, type ReactNode } from "react";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Dialog, DialogClose, DialogContent, DialogTrigger } from "@/components/ui/dialog";
import { FormField } from "@/components/ui/form-field";
import { Textarea } from "@/components/ui/input";
import { useToast } from "@/components/ui/toast";
import type { ActionResult } from "@/features/shared/action-result";
import type { Publication } from "@/lib/api/types";

/** Confirmation with required notes, for the two actions that change what learners get. */
export function NotesDialog({
  trigger,
  title,
  description,
  confirmLabel,
  initialNotes = "",
  action,
}: {
  trigger: ReactNode;
  title: string;
  description: string;
  confirmLabel: string;
  initialNotes?: string;
  action: (notes: string) => Promise<ActionResult<Publication>>;
}) {
  const router = useRouter();
  const notify = useToast();
  const [open, setOpen] = useState(false);
  const [notes, setNotes] = useState(initialNotes);
  const [failure, setFailure] = useState<string | null>(null);
  const [pending, startTransition] = useTransition();

  function change(next: boolean) {
    if (pending) return;
    setOpen(next);
    setNotes(initialNotes);
    setFailure(null);
  }

  function submit() {
    setFailure(null);
    startTransition(async () => {
      const result = await action(notes);
      if (result.ok) {
        setOpen(false);
        notify({ title: `Version ${result.data.version} is live`, tone: "success" });
        router.refresh();
      } else if (result.kind === "expired") {
        router.push("/login?reason=expired");
      } else {
        setFailure(result.message);
        // The draft or history may have moved on; show the current state behind the dialog.
        router.refresh();
      }
    });
  }

  return (
    <Dialog open={open} onOpenChange={change}>
      <DialogTrigger asChild>{trigger}</DialogTrigger>
      <DialogContent title={title} description={description}>
        <form
          className="mt-4 flex flex-col gap-4"
          onSubmit={(event) => {
            event.preventDefault();
            submit();
          }}
        >
          {failure && <Alert tone="danger">{failure}</Alert>}
          <FormField label="Notes" hint="Shown in the version history." required>
            <Textarea
              value={notes}
              maxLength={2000}
              onChange={(event) => setNotes(event.target.value)}
            />
          </FormField>
          <div className="flex justify-end gap-2">
            <DialogClose asChild>
              <Button variant="secondary" disabled={pending}>
                Cancel
              </Button>
            </DialogClose>
            <Button type="submit" loading={pending} disabled={!notes.trim()}>
              {confirmLabel}
            </Button>
          </div>
        </form>
      </DialogContent>
    </Dialog>
  );
}
