"use client";

import { useRouter } from "next/navigation";
import { useTransition } from "react";

import { Button } from "@/components/ui/button";
import { ConfirmDialog } from "@/components/ui/dialog";
import { useToast } from "@/components/ui/toast";
import type { Category } from "@/lib/api/types";

import { moveCategoryAction, setCategoryStatusAction } from "./actions";
import { CategoryFormDialog } from "./category-form-dialog";

export function CategoryRowActions({
  category,
  isFirst,
  isLast,
  nextSortOrder,
}: {
  category: Category;
  isFirst: boolean;
  isLast: boolean;
  nextSortOrder: number;
}) {
  const router = useRouter();
  const notify = useToast();
  const [moving, startMove] = useTransition();

  function move(direction: "up" | "down") {
    startMove(async () => {
      const result = await moveCategoryAction(category.id, direction);
      if (!result.ok)
        notify({ title: "Could not reorder", description: result.message, tone: "danger" });
      router.refresh();
    });
  }

  async function setStatus(status: "archived" | "draft") {
    const result = await setCategoryStatusAction(
      { id: category.id, revision: category.revision },
      status,
    );
    if (!result.ok) {
      notify({ title: "Could not update category", description: result.message, tone: "danger" });
      if (result.kind === "conflict") router.refresh();
      return;
    }
    notify({
      title: status === "archived" ? "Category archived" : "Category restored as draft",
      tone: "success",
    });
    router.refresh();
  }

  return (
    <div className="flex flex-wrap items-center justify-end gap-1">
      <Button
        size="sm"
        variant="ghost"
        disabled={isFirst || moving}
        onClick={() => move("up")}
        aria-label={`Move ${category.title} up`}
      >
        ↑
      </Button>
      <Button
        size="sm"
        variant="ghost"
        disabled={isLast || moving}
        onClick={() => move("down")}
        aria-label={`Move ${category.title} down`}
      >
        ↓
      </Button>
      <CategoryFormDialog
        category={category}
        nextSortOrder={nextSortOrder}
        trigger={
          <Button size="sm" variant="secondary" aria-label={`Edit ${category.title}`}>
            Edit
          </Button>
        }
      />
      {category.status === "archived" ? (
        <Button size="sm" variant="ghost" onClick={() => setStatus("draft")}>
          Restore
        </Button>
      ) : (
        <ConfirmDialog
          trigger={
            <Button size="sm" variant="ghost" aria-label={`Archive ${category.title}`}>
              Archive
            </Button>
          }
          title={`Archive “${category.title}”?`}
          description="Archived categories are not offered to learners after the next publish. Words keep their assignment and you can restore the category later."
          confirmLabel="Archive category"
          destructive
          onConfirm={() => setStatus("archived")}
        />
      )}
    </div>
  );
}
