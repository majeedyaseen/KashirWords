/**
 * MOCK MODE E2E (STUDIO_API_MODE=mock): lesson builder and learning-path editor against the
 * in-process mock API. Not a backend integration test. Only the last test writes learning paths.
 */
import { expect, test } from "@playwright/test";

import { accounts, expectAccessible, signIn } from "./helpers";

const unique = () =>
  `E2E lesson ${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;

test("lessons list shows the legacy lessons and filters by category", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/lessons");
  const table = page.getByRole("table", { name: "Lessons" });
  await expect(table.getByRole("link", { name: "Fruit basket" })).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s4-lessons.png" });
  await page.getByRole("combobox", { name: "Category" }).selectOption({ label: "Colors" });
  await page.getByRole("button", { name: "Apply filter" }).click();
  await expect(page).toHaveURL(/categoryId=/);
  await expect(table.getByRole("link", { name: "Bright colors" })).toBeVisible();
  await expect(table.getByRole("link", { name: "Fruit basket" })).toHaveCount(0);
});

test("build a lesson: validation, words, exercises, save, edit, reload", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/lessons/new");
  await page.getByRole("button", { name: "Create draft" }).click();
  await expect(page.getByText("Enter a title.")).toBeVisible();
  await expect(page.getByText("Add at least one word.")).toBeVisible();

  const title = unique();
  await page.getByRole("textbox", { name: "Title" }).fill(title);
  await page.getByRole("combobox", { name: "Category" }).selectOption({ label: "Fruits" });
  await page.getByRole("searchbox", { name: "Find words to add" }).fill("apple");
  await page.getByRole("button", { name: "Add Apple", exact: true }).click();
  await page.getByRole("searchbox", { name: "Find words to add" }).fill("banana");
  await page.getByRole("button", { name: "Add Banana" }).click();
  await page.getByRole("button", { name: "Move Banana up" }).click();

  await page.getByRole("button", { name: "Add exercise" }).click();
  await page.getByRole("button", { name: "Add exercise" }).click();
  const second = page.getByRole("group", { name: "Exercise 2", exact: true });
  await second
    .getByRole("combobox", { name: "Type" })
    .selectOption({ label: "Picture recognition" });
  await second.getByRole("spinbutton", { name: "Answer choices" }).fill("4");
  await expect(page.getByText(/asks for 4 answer choices but the lesson has 2/)).toBeVisible();
  await second.getByRole("spinbutton", { name: "Questions" }).fill("21");
  await page.getByRole("button", { name: "Create draft" }).click();
  await expect(second.getByText("At most 20.")).toBeVisible();
  await second.getByRole("spinbutton", { name: "Questions" }).fill("4");
  await second.getByRole("spinbutton", { name: "Answer choices" }).fill("2");
  await expectAccessible(page);
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({ path: "test-results/screenshots/s4-lesson-builder.png", fullPage: true });
  await page.getByRole("button", { name: "Create draft" }).click();

  await expect(page).toHaveURL(/\/lessons\/[0-9a-f-]{36}$/);
  await expect(page.getByText("Revision 1")).toBeVisible();
  await page.getByRole("button", { name: "Move exercise 2 up" }).click();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Revision 2")).toBeVisible();
  await page.reload();
  const order = page.getByRole("list", { name: "Lesson words in order" }).getByRole("listitem");
  await expect(order.first()).toContainText("Banana");
  await expect(
    page
      .getByRole("group", { name: "Exercise 1", exact: true })
      .getByRole("combobox", { name: "Type" }),
  ).toHaveValue("pictureRecognition");
});

test("a stale lesson opens the conflict dialog and can load the latest version", async ({
  browser,
}) => {
  const first = await browser.newPage();
  const second = await browser.newPage();
  await signIn(first, accounts.editor);
  await signIn(second, accounts.publisher);
  await first.goto("/lessons");
  await first.getByRole("link", { name: "More fruit" }).click();
  const title = (page: typeof first) => page.getByRole("textbox", { name: "Title" });
  await expect(title(first)).toHaveValue("More fruit");
  await second.goto(first.url());
  await expect(title(second)).toHaveValue("More fruit");

  await title(first).fill("More fruit (first)");
  await first.getByRole("button", { name: "Save draft" }).click();
  await expect(first.getByText("Revision 2")).toBeVisible();
  await title(second).fill("More fruit (second)");
  await second.getByRole("button", { name: "Save draft" }).click();
  const dialog = second.getByRole("dialog", { name: "This lesson was changed by someone else" });
  await expect(dialog).toBeVisible();
  await dialog.getByRole("button", { name: "Load latest version" }).click();
  await expect(title(second)).toHaveValue("More fruit (first)");
});

test("an unknown lesson shows not found", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/lessons/00000000-0000-4000-8000-000000000000");
  await expect(page.getByRole("heading", { name: "Page not found" })).toBeVisible();
});

test("learning paths: reorder, location key, validation, save, reload", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/learning-paths");
  const unit = (n: number) => page.getByRole("listitem", { name: `Unit ${n}`, exact: true });
  const title = (n: number) => unit(n).getByRole("textbox", { name: "Unit title" });
  await expect(title(1)).toHaveValue("Vegetables");
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s4-learning-paths.png" });

  await page.getByRole("button", { name: "Move unit 2 up" }).click();
  await expect(title(1)).toHaveValue("Family");
  const key = unit(1).getByRole("textbox", { name: "Map location key" });
  await key.fill("Not camel");
  await page.getByRole("button", { name: "Save learning paths" }).click();
  await expect(unit(1).getByText("Use a camelCase key such as dalLake.")).toBeVisible();
  await key.fill("testLocation");
  await unit(1).getByRole("button", { name: "Move More family up" }).click();
  await page.getByRole("button", { name: "Save learning paths" }).click();
  await expect(page.getByText("All changes saved.")).toBeVisible();

  await page.reload();
  await expect(title(1)).toHaveValue("Family");
  await expect(key).toHaveValue("testLocation");
  await expect(
    unit(1).getByRole("list", { name: "Lessons in unit 1" }).getByRole("listitem").first(),
  ).toContainText("More family");
});
