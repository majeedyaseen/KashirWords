"use client";

import { useRouter } from "next/navigation";
import { useTransition } from "react";

import { Button } from "@/components/ui/button";

import { publishAction, rollbackAction } from "./actions";
import { NotesDialog } from "./notes-dialog";

export function CheckAgainButton() {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  return (
    <Button
      variant="secondary"
      loading={pending}
      onClick={() => startTransition(() => router.refresh())}
    >
      Check again
    </Button>
  );
}

export function PublishButton({
  draftRevision,
  valid,
  warningCount,
}: {
  draftRevision: number;
  valid: boolean;
  warningCount: number;
}) {
  return (
    <NotesDialog
      trigger={<Button disabled={!valid}>Publish draft</Button>}
      title="Publish the draft?"
      description={`Learners get this content as a new version. A published version never changes, but you can roll back to it later.${
        warningCount
          ? ` ${warningCount === 1 ? "1 warning remains" : `${warningCount} warnings remain`}; unfinished items are left out.`
          : ""
      }`}
      confirmLabel="Publish new version"
      action={(notes) => publishAction(draftRevision, notes)}
    />
  );
}

export function RollbackButton({ version }: { version: number }) {
  return (
    <NotesDialog
      trigger={
        <Button size="sm" variant="secondary" aria-label={`Roll back to version ${version}`}>
          Roll back
        </Button>
      }
      title={`Roll back to version ${version}?`}
      description={`Learners get the content of version ${version} again, as a new version. The draft does not change: fix it before you publish again, or the rolled-back changes return.`}
      confirmLabel="Roll back"
      initialNotes={`Roll back to version ${version}`}
      action={(notes) => rollbackAction(version, notes)}
    />
  );
}
