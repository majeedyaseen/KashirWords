"use client";

import { Button } from "./button";
import { Dialog, DialogContent } from "./dialog";

/** Shown when the API answers 412: the item changed since this editor loaded it. */
export function ConflictDialog({
  open,
  onOpenChange,
  item,
  onLoadLatest,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** What changed, e.g. "word". */
  item: string;
  onLoadLatest: () => void;
}) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent
        title={`This ${item} was changed by someone else`}
        description="Your changes were not saved. Load the latest version to see their changes, then re-apply yours."
      >
        <div className="mt-6 flex justify-end gap-2">
          <Button variant="secondary" onClick={() => onOpenChange(false)}>
            Keep my edits on screen
          </Button>
          <Button
            onClick={() => {
              onOpenChange(false);
              onLoadLatest();
            }}
          >
            Load latest version
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
