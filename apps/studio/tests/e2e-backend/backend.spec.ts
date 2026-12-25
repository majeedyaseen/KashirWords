/**
 * REAL BACKEND integration (no mock): auth, words, categories, lessons and learning paths through
 * the Studio UI. Run with playwright.backend.config.ts against a throwaway, freshly seeded API.
 * One sign-in per role: the API limits login attempts.
 */
import { expect, test, type BrowserContext, type Page } from "@playwright/test";

import { createApiClient } from "@/lib/api/client";
import { rotateSession, signIn, signOut } from "@/lib/auth/flows";

const password = process.env.STUDIO_IT_PASSWORD!;
const unique = `IT ${Date.now().toString(36)}`;

let editor: Page;
let publisher: Page;
const contexts: BrowserContext[] = [];

test.beforeAll(async ({ browser }) => {
  const as = async (role: string) => {
    const context = await browser.newContext();
    contexts.push(context);
    const page = await context.newPage();
    await page.goto("/login");
    await page.getByLabel("Email").fill(`${role}@studio-it.test`);
    await page.getByLabel("Password").fill(password);
    await page.getByRole("button", { name: "Sign in" }).click();
    await page.waitForURL((url) => url.pathname !== "/login");
    return page;
  };
  editor = await as("contentEditor");
  publisher = await as("publisher");
});
test.afterAll(() => Promise.all(contexts.map((context) => context.close())));

async function openWord(page: Page, english: string) {
  await page.goto(`/words?q=${encodeURIComponent(english)}`);
  await page.getByRole("link", { name: english, exact: true }).click();
  await expect(page.getByRole("heading", { name: "Edit word" })).toBeVisible();
}

test("dashboard and words come from the seeded API, without a mock banner", async () => {
  await editor.goto("/dashboard");
  await expect(editor.getByText("MOCK DATA")).toHaveCount(0);
  const stats = editor.locator("dl").filter({ visible: true }).first();
  await expect(stats).toContainText("Words61");
  await expect(stats).toContainText("Lessons12");
  await editor.goto("/words");
  await expect(editor.getByRole("table", { name: "Words" }).getByRole("row")).toHaveCount(26);
  await editor.getByRole("link", { name: "Next page →" }).click();
  await expect(editor).toHaveURL(/cursor=/);
});

test("words: save, conflict, duplicate and verification rules", async () => {
  await openWord(editor, "Banana");
  await publisher.goto(editor.url());
  await expect(publisher.getByLabel(/Notes/)).toBeVisible();
  await editor.getByLabel(/Notes/).fill(unique);
  await editor.getByRole("button", { name: "Save draft" }).click();
  await expect(editor.getByText("Revision 2")).toBeVisible();
  await publisher.getByLabel(/Notes/).fill("stale");
  await publisher.getByRole("button", { name: "Save draft" }).click();
  await publisher.getByRole("button", { name: "Load latest version" }).click();
  await expect(publisher.getByLabel(/Notes/)).toHaveValue(unique);

  await publisher.getByRole("button", { name: "Mark verified" }).click();
  await publisher.getByRole("button", { name: "Save draft" }).click();
  await expect(publisher.getByText("Revision 3")).toBeVisible();
  await expect(publisher.getByText("Verified", { exact: true }).first()).toBeVisible();

  // An existing legacy spelling, entered again: warned while typing, refused on save.
  await editor.goto("/words/new");
  await editor.getByLabel(/^Translation/).fill(unique);
  await editor.getByRole("button", { name: "Add written form" }).click();
  await editor.getByLabel("Script").selectOption("Latn");
  await editor.getByLabel(/Roman written form/).fill("chount");
  await expect(editor.getByText("Possible duplicate")).toBeVisible();
  await editor.getByRole("button", { name: "Create draft" }).click();
  await expect(
    editor.getByText("Another word already has this written form").first(),
  ).toBeVisible();
  await editor.getByRole("button", { name: "Remove Roman form" }).click();
  await editor.getByRole("button", { name: "Create draft" }).click();
  await expect(editor).toHaveURL(/\/words\/[0-9a-f-]{36}$/);
});

test("categories: create, reorder, edit, archive and restore", async () => {
  await editor.goto("/categories");
  const table = editor.getByRole("table", { name: "Categories in display order" });
  await editor.getByRole("button", { name: "New category" }).click();
  await editor
    .getByRole("dialog")
    .getByLabel(/^Title/)
    .fill(unique);
  await editor.getByRole("button", { name: "Create category" }).click();
  const row = table.getByRole("row").filter({ hasText: unique });
  await expect(table.getByRole("row").last()).toContainText(unique);
  await row.getByRole("button", { name: `Move ${unique} up` }).click();
  await expect(table.getByRole("row").last()).not.toContainText(unique);
  await row.getByRole("button", { name: `Edit ${unique}` }).click();
  await editor.getByRole("dialog").getByLabel("Description").fill("Integration test");
  await editor.getByRole("button", { name: "Save category" }).click();
  await expect(row).toContainText("Integration test");
  await row.getByRole("button", { name: `Archive ${unique}` }).click();
  await editor.getByRole("button", { name: "Archive category" }).click();
  await expect(row.getByText("Archived")).toBeVisible();
  await row.getByRole("button", { name: "Restore" }).click();
  await expect(row.getByText("Draft")).toBeVisible();
});

test("lessons: create, edit and conflict", async () => {
  await editor.goto("/lessons/new");
  await editor.getByRole("textbox", { name: "Title" }).fill(unique);
  await editor.getByRole("combobox", { name: "Category" }).selectOption({ label: "Fruits" });
  await editor.getByRole("button", { name: "Add Apple", exact: true }).click();
  await editor.getByRole("button", { name: "Add Banana" }).click();
  await editor.getByRole("button", { name: "Add exercise" }).click();
  await editor.getByRole("button", { name: "Create draft" }).click();
  await expect(editor).toHaveURL(/\/lessons\/[0-9a-f-]{36}$/);
  await expect(editor.getByText("Revision 1")).toBeVisible();

  await publisher.goto(editor.url());
  const title = publisher.getByRole("textbox", { name: "Title" });
  await expect(title).toHaveValue(unique);
  await editor.getByRole("button", { name: "Move Banana up" }).click();
  await editor.getByRole("button", { name: "Save draft" }).click();
  await expect(editor.getByText("Revision 2")).toBeVisible();
  await title.fill("stale");
  await publisher.getByRole("button", { name: "Save draft" }).click();
  await publisher.getByRole("button", { name: "Load latest version" }).click();
  await expect(title).toHaveValue(unique);
  await expect(
    publisher.getByRole("list", { name: "Lesson words in order" }).getByRole("listitem").first(),
  ).toContainText("Banana");
});

test("learning paths: reorder, new unit, new lesson, conflict and reload", async () => {
  await editor.goto("/learning-paths");
  await publisher.goto("/learning-paths");
  const unit = (page: Page, n: number) =>
    page.getByRole("listitem", { name: `Unit ${n}`, exact: true });
  const title = (page: Page, n: number) =>
    unit(page, n).getByRole("textbox", { name: "Unit title" });
  await expect(title(editor, 1)).toHaveValue("Vegetables");
  await expect(title(publisher, 1)).toHaveValue("Vegetables");

  await editor.getByRole("button", { name: "Move unit 2 up" }).click();
  await editor.getByRole("button", { name: "Add unit" }).click();
  await title(editor, 7).fill(unique);
  await unit(editor, 7)
    .getByRole("combobox", { name: "Category" })
    .selectOption({ label: "Fruits" });
  await unit(editor, 7).getByLabel("Add a lesson to unit 7").selectOption({ label: unique });
  await unit(editor, 7).getByRole("button", { name: "Add lesson" }).click();
  await editor.getByRole("button", { name: "Save learning paths" }).click();
  await expect(editor.getByText("All changes saved.")).toBeVisible();
  await editor.reload();
  await expect(title(editor, 1)).toHaveValue("Family");
  await expect(title(editor, 7)).toHaveValue(unique);
  await expect(unit(editor, 7).getByRole("list")).toContainText(unique);

  await title(publisher, 1).fill("stale");
  await publisher.getByRole("button", { name: "Save learning paths" }).click();
  await publisher.getByRole("button", { name: "Load latest version" }).click();
  await expect(title(publisher, 1)).toHaveValue("Family");
});

test("sessions: rotation, refresh-token reuse and sign-out", async () => {
  const client = createApiClient({ baseUrl: process.env.STUDIO_IT_API_URL! });
  const email = "contentEditor@studio-it.test";
  const first = await signIn(client, { email, password });
  const second = await rotateSession(client, first);
  expect(second?.refreshToken).not.toBe(first.refreshToken);
  expect(await rotateSession(client, first)).toBeNull();
  expect(await rotateSession(client, second!)).toBeNull(); // Reuse revoked the whole family.

  const third = await signIn(client, { email, password });
  await signOut(client, third);
  expect(await rotateSession(client, third)).toBeNull();

  await editor.goto("/dashboard");
  await editor.getByRole("button", { name: "Sign out" }).click();
  await expect(editor).toHaveURL(/\/login/);
});
