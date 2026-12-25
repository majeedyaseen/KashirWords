"use server";

import { revalidatePath } from "next/cache";

import { failureFrom, type ActionResult, type EntityTarget } from "@/features/shared/action-result";
import {
  createCategory,
  getCategory,
  listCategories,
  reorderCategories,
  updateCategory,
} from "@/lib/api/admin";
import type { Category, CategoryInput } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { categoryFormSchema } from "./category-schema";

/** PATCH replaces every field; status is omitted so an archived category stays archived. */
function inputFrom(category: Category, overrides: Partial<CategoryInput> = {}): CategoryInput {
  return {
    title: category.title,
    description: category.description ?? null,
    themeKey: category.themeKey ?? null,
    illustrationAssetId: category.illustrationAssetId ?? null,
    sortOrder: category.sortOrder,
    ...overrides,
  };
}

export async function saveCategoryAction(
  target: EntityTarget | null,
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
    if (target) {
      const existing = await getCategory(target.id);
      saved = await updateCategory(target.id, target.revision, inputFrom(existing, fields));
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
  target: EntityTarget,
  status: "archived" | "draft",
): Promise<ActionResult<Category>> {
  await requireSession();
  try {
    const existing = await getCategory(target.id);
    const saved = await updateCategory(target.id, target.revision, inputFrom(existing, { status }));
    revalidatePath("/categories");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}

/** Swaps the category with its neighbour; the API stores the whole order in one transaction. */
export async function moveCategoryAction(
  id: string,
  direction: "up" | "down",
): Promise<ActionResult> {
  await requireSession();
  try {
    const order = (await listCategories())
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .map((category) => category.id);
    const from = order.indexOf(id);
    const to = direction === "up" ? from - 1 : from + 1;
    if (from < 0 || to < 0 || to >= order.length) return { ok: true, data: undefined };
    [order[from], order[to]] = [order[to]!, order[from]!];
    await reorderCategories(order);
    revalidatePath("/categories");
    return { ok: true, data: undefined };
  } catch (error) {
    return failureFrom(error);
  }
}
