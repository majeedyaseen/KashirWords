"use server";

import { revalidatePath } from "next/cache";

import { failureFrom, type ActionResult } from "@/features/shared/action-result";
import { createCategory, listCategories, updateCategory } from "@/lib/api/admin";
import type { Category, CategoryInput } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { categoryFormSchema } from "./category-schema";

function inputFrom(category: Category, overrides: Partial<CategoryInput> = {}): CategoryInput {
  return {
    title: category.title,
    description: category.description ?? null,
    themeKey: category.themeKey ?? null,
    illustrationAssetId: category.illustrationAssetId ?? null,
    sortOrder: category.sortOrder,
    status: category.status,
    ...overrides,
  };
}

export async function saveCategoryAction(
  id: string | null,
  values: unknown,
): Promise<ActionResult<Category>> {
  await requireSession();
  const parsed = categoryFormSchema.safeParse(values);
  if (!parsed.success) {
    return { ok: false, kind: "validation", message: "Some fields need attention." };
  }
  const fields = {
    title: parsed.data.title,
    description: parsed.data.description || null,
    themeKey: parsed.data.themeKey || null,
    sortOrder: parsed.data.sortOrder,
  };
  try {
    let saved: Category;
    if (id) {
      const existing = (await listCategories()).find((category) => category.id === id);
      if (!existing)
        return { ok: false, kind: "error", message: "This category no longer exists." };
      saved = await updateCategory(id, inputFrom(existing, fields));
    } else {
      saved = await createCategory(fields);
    }
    revalidatePath("/categories");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}

export async function setCategoryStatusAction(
  id: string,
  status: "archived" | "draft",
): Promise<ActionResult<Category>> {
  await requireSession();
  try {
    const existing = (await listCategories()).find((category) => category.id === id);
    if (!existing) return { ok: false, kind: "error", message: "This category no longer exists." };
    const saved = await updateCategory(id, inputFrom(existing, { status }));
    revalidatePath("/categories");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}

/**
 * Swaps the sort order with the neighbouring category. The contract has no bulk reorder, so this
 * is two PATCH calls (not atomic); equal sort orders are spread out first.
 */
export async function moveCategoryAction(
  id: string,
  direction: "up" | "down",
): Promise<ActionResult> {
  await requireSession();
  try {
    const categories = (await listCategories()).sort((a, b) => a.sortOrder - b.sortOrder);
    const index = categories.findIndex((category) => category.id === id);
    const neighbourIndex = direction === "up" ? index - 1 : index + 1;
    const current = categories[index];
    const neighbour = categories[neighbourIndex];
    if (!current || !neighbour) return { ok: true, data: undefined };

    let currentOrder = neighbour.sortOrder;
    const neighbourOrder = current.sortOrder;
    if (currentOrder === neighbourOrder) {
      currentOrder = direction === "up" ? neighbourOrder - 1 : neighbourOrder + 1;
    }
    await updateCategory(neighbour.id, inputFrom(neighbour, { sortOrder: neighbourOrder }));
    await updateCategory(current.id, inputFrom(current, { sortOrder: currentOrder }));
    revalidatePath("/categories");
    return { ok: true, data: undefined };
  } catch (error) {
    return failureFrom(error);
  }
}
